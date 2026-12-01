import 'dart:ui' show TextDirection;

final RegExp _rtlCharPattern = RegExp(r'[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]');

/// Returns true when [text] contains Persian, Arabic, or Hebrew script characters.
bool isRtlText(String text) => _rtlCharPattern.hasMatch(text);

/// Picks [TextDirection.rtl] for Persian/Arabic/Hebrew text and [TextDirection.ltr] otherwise.
TextDirection textDirectionFor(String text) =>
    isRtlText(text) ? TextDirection.rtl : TextDirection.ltr;
