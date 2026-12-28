import 'package:flutter/services.dart';

/// Zero-width space prepended to paragraphs after the first (`index > 0`).
///
/// Forces soft keyboards on Android and iOS to emit an edit when backspace is
/// pressed at offset 0 so the paragraph can merge with the one above it.
/// Stripped from all logical text, selections, and clipboard operations.
const String kBackspaceSentinel = '\u200B';

/// Returns whether the edit from [oldValue] to [newValue] deleted only the
/// leading [kBackspaceSentinel].
bool isSentinelBackspace(TextEditingValue oldValue, TextEditingValue newValue) {
  if (!oldValue.text.startsWith(kBackspaceSentinel)) return false;
  if (oldValue.composing.isValid && !oldValue.composing.isCollapsed) {
    return false;
  }
  if (newValue.text.length != oldValue.text.length - 1) return false;
  final sel = oldValue.selection;
  if (!sel.isValid || sel.baseOffset > 1 || sel.extentOffset > 1) return false;
  return oldValue.text.substring(1) == newValue.text;
}

/// Removes a leading [kBackspaceSentinel] from [rawText] when [hasSentinel] is
/// `true`.
String stripSentinel(String rawText, bool hasSentinel) {
  if (hasSentinel && rawText.startsWith(kBackspaceSentinel)) {
    return rawText.substring(1);
  }
  return rawText;
}

/// Converts a raw controller offset into a clamped logical offset.
int rawToLogicalOffset(
  int rawOffset,
  String rawText,
  bool hasSentinel,
  int logicalLength,
) {
  final shift = hasSentinel && rawText.startsWith(kBackspaceSentinel) ? 1 : 0;
  return (rawOffset - shift).clamp(0, logicalLength);
}

/// Converts a logical text offset into a clamped raw controller offset.
int logicalToRawOffset(int logicalOffset, String rawText, bool hasSentinel) {
  final shift = hasSentinel && rawText.startsWith(kBackspaceSentinel) ? 1 : 0;
  return (logicalOffset + shift).clamp(shift, rawText.length);
}

/// Converts a raw [TextEditingValue] selection into a valid logical selection.
TextSelection toLogicalSelection(TextEditingValue value, bool hasSentinel) {
  final sel = value.selection;
  if (!hasSentinel) {
    if (!sel.isValid) {
      return TextSelection.collapsed(offset: value.text.length);
    }
    return shiftSelection(sel, 0, 0, value.text.length);
  }
  final shift = value.text.startsWith(kBackspaceSentinel) ? -1 : 0;
  final logicalLength = (value.text.length + shift).clamp(0, value.text.length);
  if (!sel.isValid) return TextSelection.collapsed(offset: logicalLength);
  return shiftSelection(sel, shift, 0, logicalLength);
}

/// Converts [logicalSelection] into a raw controller selection for a buffer of
/// length [rawLength].
TextSelection toRawSelection(
  TextSelection logicalSelection,
  bool hasSentinel,
  int rawLength,
) {
  final minOffset = hasSentinel && rawLength > 0 ? 1 : 0;
  if (!logicalSelection.isValid) {
    return TextSelection.collapsed(offset: rawLength);
  }
  final shift = hasSentinel ? 1 : 0;
  return shiftSelection(logicalSelection, shift, minOffset, rawLength);
}

/// Shifts [selection] endpoints by [delta] and clamps them to
/// `[minOffset, maxOffset]`.
TextSelection shiftSelection(
  TextSelection selection,
  int delta,
  int minOffset,
  int maxOffset,
) {
  if (!selection.isValid) return selection;
  final lower = minOffset <= maxOffset ? minOffset : maxOffset;
  return selection.copyWith(
    baseOffset: (selection.baseOffset + delta).clamp(lower, maxOffset),
    extentOffset: (selection.extentOffset + delta).clamp(lower, maxOffset),
  );
}

/// Keeps [selection] endpoints past the leading sentinel at offset 0.
TextSelection clampSentinelSelection(TextSelection selection, int textLength) {
  if (textLength <= 0 || !selection.isValid) return selection;
  final base = selection.baseOffset == 0 ? 1 : selection.baseOffset;
  final extent = selection.extentOffset == 0 ? 1 : selection.extentOffset;
  if (base == selection.baseOffset && extent == selection.extentOffset) {
    return selection;
  }
  return selection.copyWith(
    baseOffset: base.clamp(1, textLength),
    extentOffset: extent.clamp(1, textLength),
  );
}
