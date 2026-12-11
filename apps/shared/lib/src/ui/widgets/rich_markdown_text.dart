import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/platform_links.dart';
import '../../core/text_direction_util.dart';
import '../theme.dart';

/// Renders inline Markdown (`**bold**`, `__bold__`, `*italic*`, `_italic_`,
/// `` `code` ``, `~~strike~~`, `[label](https://...)`, and bare `https://...`
/// URLs) with clickable links, RTL/LTR auto-directionality, and proper
/// lifecycle management for [TapGestureRecognizer]s.
class RichMarkdownText extends StatefulWidget {
  const RichMarkdownText(
    this.text, {
    super.key,
    this.style,
    this.textDirection,
    this.maxLines,
    this.overflow,
    this.selectable = false,
  });

  final String text;
  final TextStyle? style;
  final TextDirection? textDirection;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool selectable;

  @override
  State<RichMarkdownText> createState() => _RichMarkdownTextState();
}

class _RichMarkdownTextState extends State<RichMarkdownText> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  static final RegExp _mathRe = RegExp(r'\$\$([^$]+)\$\$|\$([^$]+)\$');
  static final RegExp _tokenRe = RegExp(
    r'\*\*(.+?)\*\*|'
    r'__(.+?)__|'
    r'`([^`]+)`|'
    r'\[([^\]]+)\]\((https?://[^)\s]+)\)|'
    r'(https?://[^\s<>\[\]()]+)|'
    r'~~(.+?)~~|'
    r'\*([^*\s][^*]*?)\*|'
    r'(?<![A-Za-z0-9_])_([^_\s][^_]*?)_(?![A-Za-z0-9_])',
  );

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void didUpdateWidget(covariant RichMarkdownText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _disposeRecognizers();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  TapGestureRecognizer _linkRecognizer(String url) {
    final r = TapGestureRecognizer()..onTap = () => unawaited(openExternal(url));
    _recognizers.add(r);
    return r;
  }

  (String cleanUrl, String trailing) _splitTrailingPunctuation(String rawUrl) {
    var end = rawUrl.length;
    while (end > 0) {
      final ch = rawUrl[end - 1];
      if (ch == '.' || ch == ',' || ch == ';' || ch == ':' || ch == '!' || ch == '?') {
        end--;
      } else {
        break;
      }
    }
    return (rawUrl.substring(0, end), rawUrl.substring(end));
  }

  TextSpan _buildSpan(String input, TextStyle base) {
    final cleaned = input
        .replaceAllMapped(_mathRe, (m) => (m.group(1) ?? m.group(2) ?? '').trim());
    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final m in _tokenRe.allMatches(cleaned)) {
      if (m.start > cursor) {
        spans.add(TextSpan(text: cleaned.substring(cursor, m.start)));
      }
      if (m.group(1) != null || m.group(2) != null) {
        final boldText = m.group(1) ?? m.group(2)!;
        spans.add(
          _buildSpan(
            boldText,
            base.copyWith(fontWeight: FontWeight.w700, color: Ox.text),
          ),
        );
      } else if (m.group(3) != null) {
        spans.add(
          TextSpan(
            text: ' ${m.group(3)!} ',
            style: base.copyWith(
              fontFamily: Ox.mono,
              fontFamilyFallback: Ox.monoFallback,
              fontSize: ((base.fontSize ?? 13.5) - 0.8).clamp(10.0, 24.0),
              fontWeight: FontWeight.w600,
              color: Ox.link,
              backgroundColor: Ox.blueWash,
            ),
          ),
        );
      } else if (m.group(4) != null && m.group(5) != null) {
        final label = m.group(4)!;
        final url = m.group(5)!;
        spans.add(
          TextSpan(
            text: label,
            recognizer: _linkRecognizer(url),
            style: base.copyWith(
              color: Ox.link,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
              decorationColor: Ox.link.withValues(alpha: 0.65),
            ),
          ),
        );
      } else if (m.group(6) != null) {
        final (url, trailing) = _splitTrailingPunctuation(m.group(6)!);
        if (url.isNotEmpty) {
          spans.add(
            TextSpan(
              text: url,
              recognizer: _linkRecognizer(url),
              style: base.copyWith(
                color: Ox.link,
                fontWeight: FontWeight.w500,
                decoration: TextDecoration.underline,
                decorationColor: Ox.link.withValues(alpha: 0.60),
              ),
            ),
          );
        }
        if (trailing.isNotEmpty) {
          spans.add(TextSpan(text: trailing));
        }
      } else if (m.group(7) != null) {
        spans.add(
          _buildSpan(
            m.group(7)!,
            base.copyWith(decoration: TextDecoration.lineThrough, color: Ox.tertiary),
          ),
        );
      } else if (m.group(8) != null || m.group(9) != null) {
        final italicText = m.group(8) ?? m.group(9)!;
        spans.add(
          _buildSpan(
            italicText,
            base.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      }
      cursor = m.end;
    }

    if (cursor < cleaned.length) {
      spans.add(TextSpan(text: cleaned.substring(cursor)));
    }
    return TextSpan(style: base, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final base = widget.style ?? Ox.body(13.5, color: Ox.text, height: 1.45);
    final dir = widget.textDirection ?? textDirectionFor(widget.text);
    final span = _buildSpan(widget.text, base);

    if (widget.selectable && widget.maxLines == null) {
      return SelectableText.rich(
        span,
        textDirection: dir,
      );
    }
    return Text.rich(
      span,
      textDirection: dir,
      maxLines: widget.maxLines,
      overflow: widget.overflow ?? (widget.maxLines != null ? TextOverflow.ellipsis : TextOverflow.clip),
      softWrap: true,
    );
  }
}

/// Renders full multi-line Markdown (headings, checklists, bullet/numbered lists,
/// code fences, blockquotes, dividers, and rich inline formatting).
class RichMarkdownBlock extends StatelessWidget {
  const RichMarkdownBlock(
    this.markdown, {
    super.key,
    this.baseStyle,
    this.selectable = false,
  });

  final String markdown;
  final TextStyle? baseStyle;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final lines = markdown.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    final blocks = <Widget>[];
    final bodyStyle = baseStyle ?? Ox.body(12.5, color: Ox.secondary, height: 1.48);
    var inCodeBlock = false;
    final codeLines = <String>[];

    void flushCodeBlock() {
      if (codeLines.isEmpty) return;
      if (blocks.isNotEmpty) blocks.add(const SizedBox(height: 8));
      blocks.add(
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: Ox.darkMode ? const Color(0xFF070C16) : Ox.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Ox.hairline),
          ),
          child: SelectableText(
            codeLines.join('\n'),
            style: Ox.code(11.5, color: Ox.link, height: 1.42),
          ),
        ),
      );
      codeLines.clear();
    }

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.startsWith('```')) {
        if (inCodeBlock) {
          flushCodeBlock();
          inCodeBlock = false;
        } else {
          inCodeBlock = true;
        }
        continue;
      }
      if (inCodeBlock) {
        codeLines.add(rawLine);
        continue;
      }
      if (trimmed.isEmpty) {
        if (blocks.isNotEmpty) blocks.add(const SizedBox(height: 6));
        continue;
      }

      if (RegExp(r'^([-*_])\1{2,}$').hasMatch(trimmed)) {
        if (blocks.isNotEmpty) blocks.add(const SizedBox(height: 8));
        blocks.add(Container(height: 1, color: Ox.hairline));
        blocks.add(const SizedBox(height: 8));
        continue;
      }

      final headingMatch = RegExp(r'^(#{1,6})\s+(.+)$').firstMatch(trimmed);
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final title = headingMatch.group(2)!.trim();
        if (blocks.isNotEmpty) blocks.add(SizedBox(height: level <= 2 ? 12 : 9));
        final hSize = level == 1 ? 14.5 : (level == 2 ? 13.5 : 13.0);
        blocks.add(
          RichMarkdownText(
            title,
            textDirection: textDirectionFor(title),
            style: Ox.body(hSize, weight: FontWeight.w700, color: Ox.text, height: 1.35),
            selectable: selectable,
          ),
        );
        blocks.add(const SizedBox(height: 4));
        continue;
      }

      final taskMatch = RegExp(r'^[-*+]\s+\[([ xX])\]\s+(.+)$').firstMatch(trimmed);
      if (taskMatch != null) {
        final checked = taskMatch.group(1)!.toLowerCase() == 'x';
        final content = taskMatch.group(2)!.trim();
        final dir = textDirectionFor(content);
        if (blocks.isNotEmpty) blocks.add(const SizedBox(height: 6));
        blocks.add(
          Directionality(
            textDirection: dir,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    checked ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                    size: 15,
                    color: checked ? Ox.success : Ox.tertiary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RichMarkdownText(
                    content,
                    textDirection: dir,
                    style: bodyStyle,
                    selectable: selectable,
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      final bulletMatch = RegExp(r'^[-*+•]\s+(.+)$').firstMatch(trimmed);
      if (bulletMatch != null) {
        final content = bulletMatch.group(1)!.trim();
        final leadingSpaces = rawLine.length - rawLine.trimLeft().length;
        final indent = leadingSpaces >= 2 ? 14.0 : 0.0;
        final dir = textDirectionFor(content);
        if (blocks.isNotEmpty) blocks.add(const SizedBox(height: 6));
        blocks.add(
          Directionality(
            textDirection: dir,
            child: Padding(
              padding: EdgeInsets.only(left: dir == TextDirection.ltr ? indent : 0, right: dir == TextDirection.rtl ? indent : 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6.5),
                    child: Container(
                      width: indent > 0 ? 4.5 : 5.5,
                      height: indent > 0 ? 4.5 : 5.5,
                      decoration: BoxDecoration(
                        color: indent > 0 ? Ox.tertiary : Ox.blue,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: RichMarkdownText(
                      content,
                      textDirection: dir,
                      style: bodyStyle,
                      selectable: selectable,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        continue;
      }

      final numMatch = RegExp(r'^(\d+[.)])\s+(.+)$').firstMatch(trimmed);
      if (numMatch != null) {
        final marker = numMatch.group(1)!;
        final content = numMatch.group(2)!.trim();
        final dir = textDirectionFor(content);
        if (blocks.isNotEmpty) blocks.add(const SizedBox(height: 6));
        blocks.add(
          Directionality(
            textDirection: dir,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    marker,
                    style: Ox.body(12, weight: FontWeight.w700, color: Ox.blue, height: 1.45),
                  ),
                ),
                Expanded(
                  child: RichMarkdownText(
                    content,
                    textDirection: dir,
                    style: bodyStyle,
                    selectable: selectable,
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      final quoteMatch = RegExp(r'^>\s*(.+)$').firstMatch(trimmed);
      if (quoteMatch != null) {
        final content = quoteMatch.group(1)!.trim();
        final dir = textDirectionFor(content);
        if (blocks.isNotEmpty) blocks.add(const SizedBox(height: 6));
        blocks.add(
          Directionality(
            textDirection: dir,
            child: Container(
              padding: EdgeInsets.only(
                left: dir == TextDirection.ltr ? 10 : 0,
                right: dir == TextDirection.rtl ? 10 : 0,
                top: 2,
                bottom: 2,
              ),
              decoration: BoxDecoration(
                border: Border(
                  left: dir == TextDirection.ltr
                      ? BorderSide(color: Ox.blue.withValues(alpha: 0.65), width: 2.5)
                      : BorderSide.none,
                  right: dir == TextDirection.rtl
                      ? BorderSide(color: Ox.blue.withValues(alpha: 0.65), width: 2.5)
                      : BorderSide.none,
                ),
              ),
              child: RichMarkdownText(
                content,
                textDirection: dir,
                style: bodyStyle.copyWith(fontStyle: FontStyle.italic),
                selectable: selectable,
              ),
            ),
          ),
        );
        continue;
      }

      if (blocks.isNotEmpty) blocks.add(const SizedBox(height: 5));
      blocks.add(
        RichMarkdownText(
          trimmed,
          textDirection: textDirectionFor(trimmed),
          style: bodyStyle,
          selectable: selectable,
        ),
      );
    }

    flushCodeBlock();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: blocks,
    );
  }
}
