import 'package:flutter/services.dart';

import '../models/paragraph_item.dart';
import 'sentinel_utils.dart';

/// Callback invoked when newline input splits a paragraph into multiple parts.
typedef SplitParagraphCallback = void Function(
  List<String> parts,
  int targetPartIndex,
  int targetCursor,
);

/// [TextInputFormatter] that intercepts newline splits, soft-keyboard backspace
/// merges, and sentinel preservation for a single [ParagraphItem].
class ParagraphInputFormatter extends TextInputFormatter {
  /// Creates a paragraph input formatter.
  ParagraphInputFormatter({
    required this.item,
    required this.onSplit,
    required this.onBackspaceAtStart,
  });

  /// Paragraph associated with this formatter.
  final ParagraphItem item;

  /// Invoked when inserted text contains `\n` or `\r`.
  SplitParagraphCallback onSplit;

  /// Invoked when the leading sentinel is deleted via soft-keyboard backspace.
  VoidCallback onBackspaceAtStart;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (item.isRemoved) return oldValue;

    final hasSentinel = item.hasSentinel;
    final hasLeadingSentinel =
        hasSentinel && newValue.text.startsWith(kBackspaceSentinel);

    // Fast path (99% of typing): no line break and sentinel intact.
    final sentinelOk = !hasSentinel || hasLeadingSentinel;
    if (sentinelOk &&
        !newValue.text.contains('\n') &&
        !newValue.text.contains('\r')) {
      if (!hasSentinel) return newValue;
      final clampedSelection = clampSentinelSelection(
        newValue.selection,
        newValue.text.length,
      );
      if (identical(clampedSelection, newValue.selection)) {
        return newValue;
      }
      return newValue.copyWith(selection: clampedSelection);
    }

    // Soft-keyboard IME backspace removing the leading sentinel at offset 0.
    if (hasSentinel &&
        !hasLeadingSentinel &&
        isSentinelBackspace(oldValue, newValue)) {
      onBackspaceAtStart();
      return oldValue;
    }

    // Full text replacement without line breaks (e.g., IME replace-all):
    // restore the sentinel without merging the paragraph.
    if (!newValue.text.contains('\n') && !newValue.text.contains('\r')) {
      final restoredText = '$kBackspaceSentinel${newValue.text}';
      final restoredSelection = shiftSelection(
        newValue.selection,
        1,
        1,
        restoredText.length,
      );
      return TextEditingValue(
        text: restoredText,
        selection: restoredSelection,
        composing: TextRange.empty,
      );
    }

    // Enter key or multi-line paste: normalize CRLF/CR and split paragraphs.
    final logicalText = hasLeadingSentinel
        ? newValue.text.substring(1)
        : newValue.text;
    final rawCursor = newValue.selection.end >= 0
        ? newValue.selection.end
        : newValue.text.length;
    final logicalCursor = (hasLeadingSentinel ? rawCursor - 1 : rawCursor)
        .clamp(0, logicalText.length);

    final hasCarriageReturn = logicalText.contains('\r');
    final normalized = hasCarriageReturn
        ? logicalText.replaceAll('\r\n', '\n').replaceAll('\r', '\n')
        : logicalText;
    final cursorAfterNorm = hasCarriageReturn
        ? logicalText
              .substring(0, logicalCursor)
              .replaceAll('\r\n', '\n')
              .replaceAll('\r', '\n')
              .length
              .clamp(0, normalized.length)
        : logicalCursor;

    final parts = normalized.split('\n');
    var targetPartIndex = 0;
    var lastNewlineIndex = -1;
    for (var i = 0; i < cursorAfterNorm; i++) {
      if (normalized.codeUnitAt(i) == 0x0A) {
        targetPartIndex++;
        lastNewlineIndex = i;
      }
    }
    targetPartIndex = targetPartIndex.clamp(0, parts.length - 1);
    final targetCursor = (cursorAfterNorm - lastNewlineIndex - 1).clamp(
      0,
      parts[targetPartIndex].length,
    );

    final offsetShift = hasSentinel ? 1 : 0;
    final firstText = hasSentinel ? '$kBackspaceSentinel${parts[0]}' : parts[0];
    final firstLogicalCursor = targetPartIndex == 0
        ? targetCursor
        : parts[0].length;
    final firstSelection = TextSelection.collapsed(
      offset: firstLogicalCursor + offsetShift,
    );

    onSplit(parts, targetPartIndex, targetCursor);

    return TextEditingValue(
      text: firstText,
      selection: firstSelection,
      composing: TextRange.empty,
    );
  }
}
