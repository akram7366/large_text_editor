import 'dart:async';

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
    this.deferEmptySentinelBackspace = false,
  });

  /// Paragraph associated with this formatter.
  final ParagraphItem item;

  /// Invoked when inserted text contains `\n` or `\r`.
  SplitParagraphCallback onSplit;

  /// Invoked when the leading sentinel is deleted via soft-keyboard backspace.
  VoidCallback onBackspaceAtStart;

  /// Whether deleting a lone leading sentinel on an empty paragraph should be
  /// briefly deferred to avoid false merges when mobile web IMEs clear `\u200B`
  /// right before emitting a newline.
  bool deferEmptySentinelBackspace;

  DateTime? _suppressAfterEnterUntil;
  DateTime? _ignoreInitialEmptySentinelUntil;
  Timer? _pendingSentinelBackspaceTimer;

  static const Duration _kEnterSuppressionWindow = Duration(milliseconds: 250);
  static const Duration _kInitialFocusGraceWindow = Duration(milliseconds: 50);
  static const Duration _kDeferredBackspaceDelay = Duration(milliseconds: 60);

  /// Suppresses trailing DOM `<textarea>` newline or sentinel-deletion echoes
  /// after an Enter key event was already handled directly.
  void markEnterKeyHandled() {
    cancelPendingBackspace();
    _suppressAfterEnterUntil = DateTime.now().add(_kEnterSuppressionWindow);
  }

  /// Briefly ignores a spurious empty DOM sync immediately after focusing a
  /// freshly mounted sentinel paragraph on mobile web.
  void markFocusGained() {
    _ignoreInitialEmptySentinelUntil = DateTime.now().add(
      _kInitialFocusGraceWindow,
    );
  }

  /// Cancels any deferred soft-keyboard sentinel backspace merge.
  void cancelPendingBackspace() {
    _pendingSentinelBackspaceTimer?.cancel();
    _pendingSentinelBackspaceTimer = null;
  }

  /// Releases any active timer held by this formatter.
  void dispose() {
    cancelPendingBackspace();
  }

  bool get _isWithinEnterSuppression {
    final until = _suppressAfterEnterUntil;
    if (until == null) return false;
    if (DateTime.now().isBefore(until)) return true;
    _suppressAfterEnterUntil = null;
    return false;
  }

  bool get _isWithinInitialFocusGrace {
    final until = _ignoreInitialEmptySentinelUntil;
    if (until == null) return false;
    if (DateTime.now().isBefore(until)) return true;
    _ignoreInitialEmptySentinelUntil = null;
    return false;
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (item.isRemoved) {
      cancelPendingBackspace();
      return oldValue;
    }

    final hasSentinel = item.hasSentinel;
    final hasLeadingSentinel =
        hasSentinel && newValue.text.startsWith(kBackspaceSentinel);

    // Fast path (99% of typing): no line break and sentinel intact.
    final sentinelOk = !hasSentinel || hasLeadingSentinel;
    if (sentinelOk &&
        !newValue.text.contains('\n') &&
        !newValue.text.contains('\r')) {
      cancelPendingBackspace();
      if (!hasSentinel) return newValue;
      if (newValue.composing.isValid && !newValue.composing.isCollapsed) {
        return newValue;
      }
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
      if (_isWithinEnterSuppression || _isWithinInitialFocusGrace) {
        return oldValue;
      }
      if (deferEmptySentinelBackspace && oldValue.text == kBackspaceSentinel) {
        cancelPendingBackspace();
        _pendingSentinelBackspaceTimer = Timer(_kDeferredBackspaceDelay, () {
          _pendingSentinelBackspaceTimer = null;
          if (!item.isRemoved) {
            onBackspaceAtStart();
          }
        });
        return oldValue;
      }
      cancelPendingBackspace();
      onBackspaceAtStart();
      return oldValue;
    }

    // Any other edit (e.g. a newline arriving right after a mobile web IME
    // cleared the lone sentinel) cancels a pending deferred backspace.
    cancelPendingBackspace();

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
      final restoredComposing =
          newValue.composing.isValid && !newValue.composing.isCollapsed
          ? TextRange(
              start: (newValue.composing.start + 1).clamp(
                1,
                restoredText.length,
              ),
              end: (newValue.composing.end + 1).clamp(1, restoredText.length),
            )
          : TextRange.empty;
      return TextEditingValue(
        text: restoredText,
        selection: restoredSelection,
        composing: restoredComposing,
      );
    }

    // Ignore trailing browser DOM newline echo if Enter was already split via
    // key event handling.
    if (_isWithinEnterSuppression) {
      return oldValue;
    }

    // Enter key or multi-line paste: normalize CRLF/CR and split paragraphs.
    var logicalText = hasLeadingSentinel
        ? newValue.text.substring(1)
        : newValue.text;
    final rawCursor = newValue.selection.end >= 0
        ? newValue.selection.end
        : newValue.text.length;
    var logicalCursor = (hasLeadingSentinel ? rawCursor - 1 : rawCursor).clamp(
      0,
      logicalText.length,
    );

    // If a browser inserted a newline before the leading sentinel (e.g.
    // "\n\u200B"), strip any stray sentinel characters so they never leak into
    // newly created paragraphs.
    if (hasSentinel &&
        !hasLeadingSentinel &&
        logicalText.contains(kBackspaceSentinel)) {
      final cleaned = StringBuffer();
      var removedBeforeCursor = 0;
      for (var i = 0; i < logicalText.length; i++) {
        if (logicalText.codeUnitAt(i) == 0x200B) {
          if (i < logicalCursor) {
            removedBeforeCursor++;
          }
          continue;
        }
        cleaned.writeCharCode(logicalText.codeUnitAt(i));
      }
      logicalText = cleaned.toString();
      logicalCursor = (logicalCursor - removedBeforeCursor).clamp(
        0,
        logicalText.length,
      );
    }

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
