import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme.dart';
import 'motion.dart';

/// A page's big title, apple.com style: a small blue eyebrow over a large tight headline.
class PageTitle extends StatelessWidget {
  const PageTitle({super.key, required this.title, this.eyebrow, this.trailing});

  final String title;
  final String? eyebrow;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final big = context.oxSize != OxSize.compact;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null)
                  Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(eyebrow!, style: Ox.eyebrow())),
                Text(title, style: Ox.headline(big ? 40 : 32)),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// A refined obsidian/paper tile with crisp 1px borders and subtle desktop hover elevation.
class OxTile extends StatefulWidget {
  const OxTile({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.color});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  State<OxTile> createState() => _OxTileState();
}

class _OxTileState extends State<OxTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tileColor = widget.color ?? Ox.tile;
    final isDefault = tileColor == Ox.tile;
    final dark = Ox.darkMode;
    final borderColor = dark
        ? (_hovered ? const Color(0xFF3F5F96) : const Color(0xFF233252))
        : (_hovered ? const Color(0xFFB0BDD8) : Ox.hairline);

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : Ox.fast,
          curve: Ox.easeOut,
          padding: widget.padding,
          decoration: BoxDecoration(
            color: dark && isDefault ? null : tileColor,
            gradient: dark && isDefault
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: _hovered
                        ? const [Color(0xFF131F36), Color(0xFF0B1222)]
                        : const [Color(0xFF10192C), Color(0xFF090E1B)],
                  )
                : null,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderColor, width: 1.1),
            boxShadow: dark
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: _hovered ? 0.34 : 0.24),
                      blurRadius: _hovered ? 22 : 16,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : Ox.tileShadow,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// An inset group of rows with a heading and an optional footnote, like iOS Settings.
/// Rows are separated by hairlines that start where the text starts.
class OxSection extends StatelessWidget {
  const OxSection({super.key, required this.title, required this.children, this.trailing, this.footer, this.icon});

  final String title;

  /// Drawn in a small blue badge before the heading.
  final IconData? icon;
  final List<Widget> children;
  final Widget? trailing;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(Padding(
          padding: const EdgeInsets.only(left: 18),
          child: Divider(height: 0.6, thickness: 0.6, color: Ox.hairlineSoft),
        ));
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(icon == null ? 18 : 4, 0, 12, 10),
            child: Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Ox.blueWash,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Ox.blue.withValues(alpha: 0.32)),
                    ),
                    child: Icon(icon, size: 17, color: Ox.link),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(child: Text(title, style: Ox.headline(19, weight: FontWeight.w600))),
                if (trailing != null) trailing!,
              ],
            ),
          ),
          RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Ox.darkMode ? const Color(0xFF263657) : Ox.hairline, width: 1.1),
                boxShadow: Ox.darkMode
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.26),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ]
                    : Ox.tileShadow,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(21),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Ox.darkMode ? null : Ox.tile,
                    gradient: Ox.darkMode
                        ? const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xF5121C31), Color(0xF50B1120)],
                          )
                        : null,
                  ),
                  child: AnimatedSize(
                    duration: Ox.medium,
                    curve: Ox.easeOut,
                    alignment: Alignment.topCenter,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
                  ),
                ),
              ),
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: Text(footer!, style: Ox.body(13, color: Ox.secondary)),
            ),
        ],
      ),
    );
  }
}

/// Padding every row in an [OxSection] shares.
const _rowPad = EdgeInsets.symmetric(horizontal: 18, vertical: 14);

/// A labelled block inside a section: a label, a control, and an optional hint below it.
class OxBlock extends StatelessWidget {
  const OxBlock({super.key, this.label, required this.child, this.hint});

  final String? label;
  final Widget child;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _rowPad,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(label!, style: Ox.body(15, weight: FontWeight.w500)),
            ),
          child,
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: AnimatedSwitcher(
                duration: Ox.medium,
                switchInCurve: Ox.easeOut,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topLeft,
                  children: [...previous, if (current != null) current],
                ),
                child: Text(hint!, key: ValueKey<String>(hint!), style: Ox.body(14, color: Ox.secondary)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Apple's segmented control: a sliding thumb under the chosen label.
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.options, required this.value, required this.onChanged});

  final Map<String, String> options;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final keys = options.keys.toList(growable: false);
    final index = keys.indexOf(value).clamp(0, keys.length - 1);
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth.isFinite ? box.maxWidth : 360.0;
        final seg = (width - 6) / keys.length;
        return Container(
          height: 40,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: Ox.field, borderRadius: BorderRadius.circular(11)),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: context.reduceMotion ? Duration.zero : Ox.medium,
                curve: Ox.easeOut,
                left: seg * index,
                top: 0,
                bottom: 0,
                width: seg,
                child: Container(
                  decoration: BoxDecoration(
                    color: Ox.darkMode ? Ox.blueWash : Ox.tile,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Ox.darkMode ? Ox.blue.withValues(alpha: 0.65) : Ox.hairline, width: 1.0),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < keys.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: i == index,
                        button: true,
                        label: options[keys[i]],
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onChanged(keys[i]),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: AnimatedDefaultTextStyle(
                                    duration: Ox.fast,
                                    style: Ox.body(14,
                                        weight: i == index ? FontWeight.w600 : FontWeight.w500,
                                        color: i == index ? Ox.text : Ox.secondary),
                                    child: Text(options[keys[i]]!, maxLines: 1),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The route icons in assets/protocols, by protocol id.
const protocolIcons = <String, String>{
  'auto': 'assets/protocols/auto.svg',
  'wg': 'assets/protocols/wg.svg',
  'masque': 'assets/protocols/masque.svg',
  'mim': 'assets/protocols/mim.svg',
  'gool': 'assets/protocols/gool.svg',
  'tor': 'assets/protocols/tor.svg',
  'bypass': 'assets/protocols/bypass.svg',
  'veylo': 'assets/protocols/veylo.svg',
  'fox': 'assets/protocols/fox.svg',
  'towix': 'assets/protocols/towix.svg',
  'dns': 'assets/protocols/dns.svg',
  'xray': 'assets/protocols/xray.svg',
  'astral': 'assets/protocols/astral.svg',
  'snispoof': 'assets/protocols/snispoof.svg',
};

/// A wrap of single-choice pills bound to a string value, each with an optional icon.
class ChoicePills extends StatelessWidget {
  const ChoicePills({super.key, required this.options, required this.value, required this.onChanged, this.icons});

  final Map<String, String> options;

  /// SVG assets (inside oryvex_shared) drawn before each label, by option key.
  final Map<String, String>? icons;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in options.entries)
          Semantics(
            button: true,
            selected: e.key == value,
            label: e.value,
            onTap: () => onChanged(e.key),
            child: ExcludeSemantics(
              child: Pressable(
                onTap: () => onChanged(e.key),
                semanticLabel: e.value,
                borderRadius: BorderRadius.circular(14),
                child: AnimatedContainer(
                  duration: context.reduceMotion ? Duration.zero : Ox.fast,
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.fromLTRB(icons?[e.key] != null ? 8 : 15, icons?[e.key] != null ? 7 : 9, 14, icons?[e.key] != null ? 7 : 9),
                  decoration: BoxDecoration(
                    color: e.key == value ? Ox.blueCta : (Ox.darkMode ? const Color(0xFF121827) : Ox.field),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: e.key == value ? Ox.blue : (Ox.darkMode ? const Color(0xFF243558) : Ox.hairline),
                      width: 1.1,
                    ),
                  ),
                  child: AnimatedDefaultTextStyle(
                    duration: context.reduceMotion ? Duration.zero : Ox.fast,
                    style: Ox.body(14,
                        weight: e.key == value ? FontWeight.w600 : FontWeight.w500,
                        color: e.key == value ? Colors.white : Ox.text),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icons?[e.key] != null) ...[
                          SvgPicture.asset(icons![e.key]!, package: 'oryvex_shared', width: 24, height: 24),
                          const SizedBox(width: 8),
                        ],
                        Text(e.value),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Kept for code that still asks for a labelled choice: pills under a label, hint below.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.label,
    this.hint,
    this.segmented = false,
    this.icons,
  });

  final Map<String, String>? icons;
  final Map<String, String> options;
  final String value;
  final ValueChanged<String> onChanged;
  final String? label;
  final String? hint;
  final bool segmented;

  @override
  Widget build(BuildContext context) {
    return OxBlock(
      label: label,
      hint: hint,
      child: segmented
          ? Segmented(options: options, value: value, onChanged: onChanged)
          : ChoicePills(options: options, value: value, onChanged: onChanged, icons: icons),
    );
  }
}

class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged(!value) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: AnimatedOpacity(
                  duration: Ox.fast,
                  opacity: enabled ? 1 : 0.45,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Ox.body(16, weight: FontWeight.w500)),
                      if (subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(subtitle!, style: Ox.body(14, color: Ox.secondary)),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Switch(value: value, onChanged: enabled ? onChanged : null),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row that opens something: label, optional value, chevron.
class NavRow extends StatelessWidget {
  const NavRow({super.key, required this.title, this.value, this.onTap, this.icon, this.iconColor});

  final String title;
  final String? value;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.985,
      borderRadius: BorderRadius.zero,
      child: Padding(
        padding: _rowPad,
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: iconColor ?? Ox.blue),
              const SizedBox(width: 12),
            ],
            Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Ox.body(16, weight: FontWeight.w500))),
            if (value != null)
              Flexible(
                child: Text(value!, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end,
                    style: Ox.body(15, color: Ox.secondary)),
              ),
            if (onTap != null) ...[
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: Ox.tertiary, size: 22),
            ],
          ],
        ),
      ),
    );
  }
}

/// A text field that commits on every change but keeps its own controller across rebuilds.
class FieldRow extends StatefulWidget {
  const FieldRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
    this.number = false,
    this.mono = false,
  });

  final String label;
  final String value;
  final String? hint;
  final bool number;
  final bool mono;
  final ValueChanged<String> onChanged;

  @override
  State<FieldRow> createState() => _FieldRowState();
}

class _FieldRowState extends State<FieldRow> {
  late final TextEditingController _c = TextEditingController(text: widget.value);
  late final FocusNode _focus = FocusNode();

  @override
  void didUpdateWidget(covariant FieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focus.hasFocus) {
      _c.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      child: TextField(
        controller: _c,
        focusNode: _focus,
        keyboardType: widget.number ? TextInputType.number : TextInputType.text,
        autocorrect: false,
        enableSuggestions: false,
        style: widget.mono || widget.number ? Ox.code(15) : Ox.body(16),
        decoration: InputDecoration(labelText: widget.label, hintText: widget.hint),
        onChanged: widget.onChanged,
      ),
    );
  }
}
