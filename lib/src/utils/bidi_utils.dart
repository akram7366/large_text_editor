import 'dart:ui';

/// Detects the base [TextDirection] of [text] using the Unicode first-strong
/// heuristic (matching Android `FIRSTSTRONG` behavior).
///
/// Scans [text] from the start and returns the direction of the first strongly
/// directional character, skipping whitespace, digits (including Arabic-Indic
/// digits), punctuation, emoji, combining marks, and `\u200B`.
///
/// Returns [fallback] if [text] is empty or contains only neutral/weak
/// characters.
TextDirection detectParagraphDirection(
  String text, {
  required TextDirection fallback,
}) {
  final length = text.length;
  for (var i = 0; i < length; i++) {
    var codeUnit = text.codeUnitAt(i);

    // Fast skip for common ASCII spaces, digits, punctuation, and sentinel.
    if (codeUnit <= 0x40 ||
        (codeUnit >= 0x5B && codeUnit <= 0x60) ||
        (codeUnit >= 0x7B && codeUnit <= 0x7F) ||
        codeUnit == 0x200B) {
      continue;
    }

    // Fast path for ASCII Latin letters (A-Z, a-z).
    if ((codeUnit >= 0x41 && codeUnit <= 0x5A) ||
        (codeUnit >= 0x61 && codeUnit <= 0x7A)) {
      return TextDirection.ltr;
    }

    // Decode UTF-16 surrogate pairs for supplementary-plane scripts.
    var codePoint = codeUnit;
    if (codeUnit >= 0xD800 && codeUnit <= 0xDBFF && i + 1 < length) {
      final low = text.codeUnitAt(i + 1);
      if (low >= 0xDC00 && low <= 0xDFFF) {
        codePoint = 0x10000 + ((codeUnit - 0xD800) << 10) + (low - 0xDC00);
        i++;
      }
    }

    if (_isStrongRtl(codePoint)) {
      return TextDirection.rtl;
    }
    if (_isStrongLtr(codePoint)) {
      return TextDirection.ltr;
    }
  }
  return fallback;
}

bool _isStrongRtl(int cp) {
  // Explicit Right-to-Left Mark (RLM).
  if (cp == 0x200F) return true;

  // Hebrew (excluding combining marks 0x0591..0x05BD, 0x05BF, etc.).
  if ((cp >= 0x05D0 && cp <= 0x05EA) ||
      (cp >= 0x05EF && cp <= 0x05F4) ||
      cp == 0x05BE ||
      cp == 0x05C0 ||
      cp == 0x05C3 ||
      cp == 0x05C6) {
    return true;
  }

  // Arabic (excluding diacritics, Arabic-Indic digits 0x0660..0x0669,
  // Extended Arabic-Indic digits 0x06F0..0x06F9, and neutral marks).
  if ((cp >= 0x061B && cp <= 0x064A) ||
      (cp >= 0x066D && cp <= 0x066F) ||
      (cp >= 0x0671 && cp <= 0x06D5) ||
      (cp >= 0x06E5 && cp <= 0x06E6) ||
      (cp >= 0x06EE && cp <= 0x06EF) ||
      (cp >= 0x06FA && cp <= 0x06FF) ||
      cp == 0x0608 ||
      cp == 0x060B ||
      cp == 0x060D) {
    return true;
  }

  // Syriac, Arabic Supplement, Thaana, NKo, Samaritan, Mandaic, Arabic Ext-A/B.
  if ((cp >= 0x0700 && cp <= 0x070D) ||
      cp == 0x0710 ||
      (cp >= 0x0712 && cp <= 0x072F) ||
      (cp >= 0x074D && cp <= 0x07A5) ||
      cp == 0x07B1 ||
      (cp >= 0x07C0 && cp <= 0x07EA) ||
      (cp >= 0x07F4 && cp <= 0x07F5) ||
      cp == 0x07FA ||
      (cp >= 0x0800 && cp <= 0x0815) ||
      (cp >= 0x0840 && cp <= 0x0858) ||
      (cp >= 0x0860 && cp <= 0x086A) ||
      (cp >= 0x0870 && cp <= 0x088E) ||
      (cp >= 0x08A0 && cp <= 0x08C9)) {
    return true;
  }

  // Hebrew & Arabic Presentation Forms (excluding neutral ornate parentheses
  // 0xFD3E..0xFD3F).
  if ((cp >= 0xFB1D && cp <= 0xFD3D) ||
      (cp >= 0xFD50 && cp <= 0xFDFF) ||
      (cp >= 0xFE70 && cp <= 0xFEFC)) {
    return true;
  }

  // Supplementary-plane RTL scripts (Phoenician, Imperial Aramaic, Adlam, etc.).
  if ((cp >= 0x10800 && cp <= 0x10FFF) || (cp >= 0x1E800 && cp <= 0x1EFFF)) {
    return true;
  }

  return false;
}

bool _isStrongLtr(int cp) {
  // Explicit Left-to-Right Mark (LRM).
  if (cp == 0x200E) return true;

  // Latin-1 Supplement letters, Latin Extended-A/B, IPA.
  if (cp == 0x00AA ||
      cp == 0x00B5 ||
      cp == 0x00BA ||
      (cp >= 0x00C0 && cp <= 0x00D6) ||
      (cp >= 0x00D8 && cp <= 0x00F6) ||
      (cp >= 0x00F8 && cp <= 0x02B8)) {
    return true;
  }

  // Greek, Cyrillic, Armenian.
  if ((cp >= 0x0370 && cp <= 0x0373) ||
      (cp >= 0x0376 && cp <= 0x0377) ||
      (cp >= 0x037A && cp <= 0x037D) ||
      cp == 0x037F ||
      (cp >= 0x0386 && cp <= 0x0482) ||
      (cp >= 0x048A && cp <= 0x052F) ||
      (cp >= 0x0531 && cp <= 0x0589)) {
    return true;
  }

  // Indic, Southeast Asian, Georgian, Hangul Jamo, Ethiopic, Cherokee,
  // Latin/Greek Extended.
  if ((cp >= 0x0900 && cp <= 0x1FFF) &&
      !(cp >= 0x1AB0 && cp <= 0x1AFF) && // Combining Diacritical Marks Extended
      !(cp >= 0x1DC0 && cp <= 0x1DFF)) {
    return true;
  }

  // CJK, Kana, Hangul, Latin ligatures, Fullwidth Latin letters.
  if ((cp >= 0x2C00 && cp <= 0x2FEF) ||
      (cp >= 0x3041 && cp <= 0x3096) ||
      (cp >= 0x30A1 && cp <= 0x30FA) ||
      ((cp >= 0x3105 && cp <= 0xD7FF) &&
          !(cp >= 0x4DC0 && cp <= 0x4DFF) && // Yijing Hexagram Symbols (ON)
          !(cp >= 0xA490 && cp <= 0xA4CF) && // Yi Radicals (ON)
          !(cp >= 0xA700 && cp <= 0xA721)) || // Modifier Tone Letters (ON)
      (cp >= 0xF900 && cp <= 0xFAFF) ||
      (cp >= 0xFB00 && cp <= 0xFB06) || // Latin Alphabetic Presentation Forms
      (cp >= 0xFF21 && cp <= 0xFF3A) ||
      (cp >= 0xFF41 && cp <= 0xFF5A) ||
      (cp >= 0xFF66 && cp <= 0xFFDC)) {
    return true;
  }

  // Supplementary-plane LTR scripts (excluding emoji 0x1F000..0x1FFFF,
  // mathematical digits 0x1D7CE..0x1D7FF, and RTL supplementary ranges).
  if ((cp >= 0x10000 && cp <= 0x107FF) ||
      ((cp >= 0x11000 && cp <= 0x1E7FF) && !(cp >= 0x1D7CE && cp <= 0x1D7FF)) ||
      (cp >= 0x20000 && cp <= 0x2FFFF)) {
    return true;
  }

  return false;
}
