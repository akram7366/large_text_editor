/// @docImport '../widgets/large_text_editor.dart';
library;

import 'dart:collection';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../models/doc_selection.dart';
import '../models/paragraph_item.dart';
import '../utils/selection_geometry.dart';

/// Manages document paragraphs, cross-paragraph selection, anchor jumps, and
/// clipboard operations for a [LargeTextEditor].
class LargeTextEditorController extends ChangeNotifier {
  /// Creates a controller, optionally seeded with [initialText].
  LargeTextEditorController({String initialText = ''}) {
    _initParagraphs(initialText);
  }

  final List<ParagraphItem> _paragraphs = <ParagraphItem>[];
  final Set<ParagraphItem> _mountedItems = <ParagraphItem>{};
  final Set<VoidCallback> _contentListeners = <VoidCallback>{};
  Map<int, int>? _idToIndex;
  int _nextId = 0;
  int _documentEpoch = 0;
  late int _anchorId;
  bool _isDisposed = false;

  /// Monotonically increasing counter bumped whenever the entire document is
  /// replaced via [text] or [clear].
  @internal
  int get documentEpoch => _documentEpoch;

  /// Paragraph identifier awaiting focus after a split, merge, or jump.
  int? pendingFocusId;

  /// Paragraph index hint paired with [pendingFocusId].
  int? pendingFocusIndex;

  /// Optional target global X coordinate paired with [pendingFocusId] when
  /// vertically navigating into a paragraph that is not mounted yet.
  double? pendingFocusGlobalX;

  /// Whether a pending vertical focus jump enters the target paragraph from its
  /// top visual line (`true`) or bottom visual line (`false`).
  bool pendingFocusFromTop = true;

  /// Active cross-paragraph selection, or `null` during normal typing.
  final ValueNotifier<DocSelection?> crossSelectionNotifier =
      ValueNotifier<DocSelection?>(null);

  /// Emits only when entering or exiting cross-paragraph selection mode so
  /// mounted [TextField] widgets do not rebuild while dragging handles.
  final ValueNotifier<bool> isCrossSelectionActive = ValueNotifier<bool>(false);

  /// All logical paragraphs in document order (unmodifiable view).
  List<ParagraphItem> get paragraphs =>
      UnmodifiableListView<ParagraphItem>(_paragraphs);

  /// Currently mounted (visible / cached) paragraph items (unmodifiable view).
  Iterable<ParagraphItem> get mountedItems =>
      UnmodifiableSetView<ParagraphItem>(_mountedItems);

  /// Total number of paragraphs in the document.
  int get paragraphCount => _paragraphs.length;

  /// Current cross-paragraph selection, or `null`.
  DocSelection? get crossSelection => crossSelectionNotifier.value;

  /// Full plain text of the document joined by `\n`, without internal sentinels.
  ///
  /// Setting this replaces all existing paragraphs, clears any active
  /// cross-paragraph selection, and notifies both structural and content
  /// listeners.
  String get text {
    if (_paragraphs.isEmpty) return '';
    if (_paragraphs.length == 1) return _paragraphs.first.text;
    final buffer = StringBuffer();
    for (var i = 0; i < _paragraphs.length; i++) {
      if (i > 0) buffer.write('\n');
      buffer.write(_paragraphs[i].text);
    }
    return buffer.toString();
  }

  set text(String value) {
    for (final item in _paragraphs) {
      item.isRemoved = true;
    }
    _paragraphs.clear();
    _mountedItems.clear();
    _invalidateIndex();
    clearCrossSelection();
    clearPendingFocus();
    _initParagraphs(value);
    _documentEpoch++;
    notifyListeners();
    notifyContentEdited();
  }

  /// Clears the document back to a single empty paragraph.
  void clear() {
    text = '';
  }

  void _initParagraphs(String initialText) {
    final normalized = initialText.contains('\r')
        ? initialText.replaceAll('\r\n', '\n').replaceAll('\r', '\n')
        : initialText;
    final lines = normalized.split('\n');
    for (var i = 0; i < lines.length; i++) {
      _paragraphs.add(
        ParagraphItem(
          id: _nextId++,
          hasSentinel: i > 0,
          initialText: lines[i],
          initialSelection: TextSelection.collapsed(
            offset: i == 0 ? lines[i].length : 0,
          ),
        ),
      );
    }
    _anchorId = _paragraphs.first.id;
  }

  /// Registers a listener invoked whenever document text content changes
  /// (including single-paragraph keystrokes without triggering structural
  /// rebuilds).
  void addContentListener(VoidCallback listener) {
    _contentListeners.add(listener);
  }

  /// Removes a previously registered content listener.
  void removeContentListener(VoidCallback listener) {
    _contentListeners.remove(listener);
  }

  /// Notifies registered content listeners that document text has changed.
  void notifyContentEdited() {
    if (_contentListeners.isEmpty) return;
    for (final listener in List<VoidCallback>.of(_contentListeners)) {
      listener();
    }
  }

  /// Registers [item] as currently mounted in the widget tree.
  void registerMounted(ParagraphItem item) {
    _mountedItems.add(item);
  }

  /// Unregisters [item] when it unmounts from the widget tree.
  void unregisterMounted(ParagraphItem item) {
    _mountedItems.remove(item);
  }

  /// Current anchor paragraph index used by `CustomScrollView.center` for O(1)
  /// jumping in very large documents.
  int get anchorIndex {
    final idx = indexOfId(_anchorId);
    if (idx != null) return idx;
    if (_paragraphs.isEmpty) return 0;
    _anchorId = _paragraphs.first.id;
    return 0;
  }

  /// Updates the center anchor paragraph to [id].
  void setAnchorId(int id) {
    if (_anchorId == id || indexOfId(id) == null) return;
    _anchorId = id;
    notifyListeners();
  }

  void _setPendingFocus(int paragraphId, int index) {
    pendingFocusId = paragraphId;
    pendingFocusIndex = index;
    pendingFocusGlobalX = null;
    pendingFocusFromTop = true;
  }

  /// Jumps directly to paragraph [index] in O(1) time and requests focus at
  /// [logicalOffset] (defaults to the start of the paragraph).
  void jumpToParagraph(int index, {int logicalOffset = 0}) {
    if (_paragraphs.isEmpty) return;
    final clampedIndex = index.clamp(0, _paragraphs.length - 1);
    final item = _paragraphs[clampedIndex];
    clearCrossSelection();
    item.setLogicalCursor(logicalOffset);
    if (_mountedItems.isEmpty) {
      _anchorId = item.id;
    }
    _setPendingFocus(item.id, clampedIndex);
    notifyListeners();
  }

  /// Resolves the current list index of paragraph [id] in amortized O(1) time.
  int? indexOfId(int id) {
    final map = _idToIndex ??= <int, int>{
      for (var i = 0; i < _paragraphs.length; i++) _paragraphs[i].id: i,
    };
    return map[id];
  }

  /// Returns the [ParagraphItem] matching [id], or `null` if not found.
  ParagraphItem? itemById(int id) {
    final idx = indexOfId(id);
    if (idx == null) return null;
    return _paragraphs[idx];
  }

  void _invalidateIndex() {
    _idToIndex = null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _contentListeners.clear();
    crossSelectionNotifier.dispose();
    isCrossSelectionActive.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Cross-paragraph selection
  // ---------------------------------------------------------------------------

  /// Sets or clears the active cross-paragraph [selection].
  ///
  /// If [selection] references a paragraph ID that is no longer present in the
  /// document, the selection is cleared so editing cannot get stuck in an
  /// inactive overlay state.
  void setCrossSelection(DocSelection? selection) {
    if (_isDisposed) return;
    var effective = selection;
    if (effective != null &&
        (indexOfId(effective.base.paragraphId) == null ||
            indexOfId(effective.extent.paragraphId) == null)) {
      effective = null;
    }
    if (crossSelectionNotifier.value == effective) return;
    crossSelectionNotifier.value = effective;
    final active = effective != null;
    if (isCrossSelectionActive.value != active) {
      isCrossSelectionActive.value = active;
    }
  }

  /// Clears any active cross-paragraph selection.
  void clearCrossSelection() {
    setCrossSelection(null);
  }

  /// Returns the active cross-paragraph selection ordered from earlier to
  /// later document position, or `null` if no selection is active.
  NormalizedDocSelection? getNormalizedCrossSelection() {
    final sel = crossSelectionNotifier.value;
    if (sel == null) return null;
    final baseIdx = indexOfId(sel.base.paragraphId);
    final extentIdx = indexOfId(sel.extent.paragraphId);
    if (baseIdx == null || extentIdx == null) return null;

    final baseLen = _paragraphs[baseIdx].text.length;
    final extentLen = _paragraphs[extentIdx].text.length;
    final basePos = DocPosition(
      paragraphId: sel.base.paragraphId,
      offset: sel.base.offset.clamp(0, baseLen),
    );
    final extentPos = DocPosition(
      paragraphId: sel.extent.paragraphId,
      offset: sel.extent.offset.clamp(0, extentLen),
    );

    final baseBeforeOrEqual =
        baseIdx < extentIdx ||
        (baseIdx == extentIdx && basePos.offset <= extentPos.offset);

    if (baseBeforeOrEqual) {
      return NormalizedDocSelection(
        start: basePos,
        end: extentPos,
        startIndex: baseIdx,
        endIndex: extentIdx,
      );
    }
    return NormalizedDocSelection(
      start: extentPos,
      end: basePos,
      startIndex: extentIdx,
      endIndex: baseIdx,
    );
  }

  /// Returns the highlighted range for [paragraphId], or `null` if unselected.
  ParagraphHighlightRange? highlightRangeForParagraph(
    int paragraphId,
    int textLength,
  ) {
    final norm = getNormalizedCrossSelection();
    if (norm == null) return null;
    final idx = indexOfId(paragraphId);
    if (idx == null || idx < norm.startIndex || idx > norm.endIndex) {
      return null;
    }

    final int start;
    final int end;
    if (norm.startIndex == norm.endIndex) {
      start = norm.start.offset.clamp(0, textLength);
      end = norm.end.offset.clamp(0, textLength);
    } else if (idx == norm.startIndex) {
      start = norm.start.offset.clamp(0, textLength);
      end = textLength;
    } else if (idx == norm.endIndex) {
      start = 0;
      end = norm.end.offset.clamp(0, textLength);
    } else {
      start = 0;
      end = textLength;
    }

    final isInteriorEmpty =
        start == end && idx > norm.startIndex && idx < norm.endIndex;
    if (start == end && !isInteriorEmpty) return null;
    return ParagraphHighlightRange(
      start: start,
      end: end,
      isInteriorEmpty: isInteriorEmpty,
    );
  }

  /// Returns the plain text inside the current cross-paragraph selection.
  String getSelectedText() {
    final norm = getNormalizedCrossSelection();
    if (norm == null) return '';

    final buffer = StringBuffer();
    for (var i = norm.startIndex; i <= norm.endIndex; i++) {
      final line = _paragraphs[i].text;
      final start = i == norm.startIndex
          ? norm.start.offset.clamp(0, line.length)
          : 0;
      final end = i == norm.endIndex
          ? norm.end.offset.clamp(0, line.length)
          : line.length;
      if (start < end) {
        buffer.write(line.substring(start, end));
      }
      if (i < norm.endIndex) {
        buffer.write('\n');
      }
    }
    return buffer.toString();
  }

  /// Copies the current cross-paragraph selection to the system [Clipboard].
  Future<void> copyCrossSelection({bool clearAfter = true}) async {
    final selected = getSelectedText();
    if (selected.isNotEmpty) {
      try {
        await Clipboard.setData(ClipboardData(text: selected));
      } on Object {
        return;
      }
    }
    if (_isDisposed) return;
    if (clearAfter) {
      final norm = getNormalizedCrossSelection();
      clearCrossSelection();
      if (norm != null) {
        focusParagraphAt(norm.end.paragraphId, norm.endIndex, norm.end.offset);
      }
    }
  }

  /// Copies and deletes the current cross-paragraph selection.
  Future<void> cutCrossSelection() async {
    final selectionSnapshot = crossSelection;
    if (selectionSnapshot == null) return;
    final selected = getSelectedText();
    if (selected.isNotEmpty) {
      try {
        await Clipboard.setData(ClipboardData(text: selected));
      } on Object {
        return;
      }
    }
    if (_isDisposed || crossSelection != selectionSnapshot) return;
    deleteCrossSelection();
  }

  /// Replaces the current cross-paragraph selection with plain text from the
  /// system [Clipboard].
  Future<void> pasteCrossSelection() async {
    final selectionSnapshot = crossSelection;
    if (selectionSnapshot == null) return;
    ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } on Object {
      return;
    }
    if (_isDisposed || crossSelection != selectionSnapshot) return;
    final pasted = data?.text;
    if (pasted == null) return;
    replaceCrossSelection(pasted);
  }

  /// Pastes [insertedText] into [item] at its current selection, splitting into
  /// multiple paragraphs when [insertedText] contains line breaks.
  void pasteIntoParagraph(ParagraphItem item, String insertedText) {
    if (item.isRemoved) return;
    final index = indexOfId(item.id);
    if (index == null) return;
    clearCrossSelection();

    final currentText = item.text;
    final sel = item.selection;
    final start = sel.isValid
        ? sel.start.clamp(0, currentText.length)
        : currentText.length;
    final end = sel.isValid
        ? sel.end.clamp(0, currentText.length)
        : currentText.length;

    final prefix = currentText.substring(0, start);
    final suffix = currentText.substring(end);
    final normalized = insertedText.contains('\r')
        ? insertedText.replaceAll('\r\n', '\n').replaceAll('\r', '\n')
        : insertedText;

    if (!normalized.contains('\n')) {
      final nextText = '$prefix$normalized$suffix';
      item.applyLogicalValue(
        nextText,
        TextSelection.collapsed(offset: prefix.length + normalized.length),
      );
      notifyContentEdited();
      return;
    }

    final parts = normalized.split('\n');
    final targetPartIndex = parts.length - 1;
    final targetCursor = parts.last.length;
    parts[0] = '$prefix${parts[0]}';
    parts[targetPartIndex] = '${parts[targetPartIndex]}$suffix';

    splitParagraph(item, parts, targetPartIndex, targetCursor);
  }

  /// Deletes the active cross-paragraph selection.
  void deleteCrossSelection() {
    replaceCrossSelection('');
  }

  /// Replaces the active cross-paragraph selection with [insertedText].
  void replaceCrossSelection(String insertedText) {
    final norm = getNormalizedCrossSelection();
    if (norm == null) return;

    final startItem = _paragraphs[norm.startIndex];
    final endItem = _paragraphs[norm.endIndex];
    final prefix = startItem.text.substring(
      0,
      norm.start.offset.clamp(0, startItem.text.length),
    );
    final suffix = endItem.text.substring(
      norm.end.offset.clamp(0, endItem.text.length),
    );

    final normalizedInsert = insertedText.contains('\r')
        ? insertedText.replaceAll('\r\n', '\n').replaceAll('\r', '\n')
        : insertedText;
    final parts = normalizedInsert.split('\n');
    final targetPartIndex = parts.length - 1;
    final targetCursor = targetPartIndex == 0
        ? prefix.length + parts[0].length
        : parts.last.length;
    if (parts.length == 1) {
      parts[0] = '$prefix${parts[0]}$suffix';
    } else {
      parts[0] = '$prefix${parts[0]}';
      parts[targetPartIndex] = '${parts[targetPartIndex]}$suffix';
    }

    final anchorIdx = indexOfId(_anchorId);
    if (anchorIdx != null &&
        anchorIdx > norm.startIndex &&
        anchorIdx <= norm.endIndex) {
      _anchorId = startItem.id;
    }

    if (norm.endIndex > norm.startIndex) {
      for (var i = norm.startIndex + 1; i <= norm.endIndex; i++) {
        _paragraphs[i].isRemoved = true;
      }
      _paragraphs.removeRange(norm.startIndex + 1, norm.endIndex + 1);
    }

    final firstSelection = targetPartIndex == 0
        ? TextSelection.collapsed(offset: targetCursor)
        : TextSelection.collapsed(offset: parts[0].length);
    startItem.applyLogicalValue(parts[0], firstSelection);

    final newItems = <ParagraphItem>[];
    for (var offset = 0; offset < parts.length - 1; offset++) {
      final partIdx = offset + 1;
      final line = parts[partIdx];
      final sel = partIdx == targetPartIndex
          ? TextSelection.collapsed(offset: targetCursor)
          : const TextSelection.collapsed(offset: 0);
      newItems.add(
        ParagraphItem(
          id: _nextId++,
          hasSentinel: true,
          initialText: line,
          initialSelection: sel,
        ),
      );
    }
    if (newItems.isNotEmpty) {
      _paragraphs.insertAll(norm.startIndex + 1, newItems);
    }

    _invalidateIndex();
    clearCrossSelection();

    final targetItem = targetPartIndex == 0
        ? startItem
        : newItems[targetPartIndex - 1];
    _setPendingFocus(targetItem.id, norm.startIndex + targetPartIndex);
    notifyListeners();
    notifyContentEdited();
  }

  /// Selects the entire document across all paragraphs in O(1) time.
  void selectAll() {
    if (_paragraphs.isEmpty) return;
    final first = _paragraphs.first;
    final last = _paragraphs.last;

    if (_paragraphs.length == 1 && first.text.isEmpty) {
      clearCrossSelection();
      first.focusNode?.requestFocus();
      return;
    }

    ContextMenuController.removeAny();
    for (final item in _mountedItems) {
      item.hideNativeSelectionOverlay();
      item.collapseSelection();
    }

    setCrossSelection(
      DocSelection(
        base: DocPosition(paragraphId: first.id, offset: 0),
        extent: DocPosition(paragraphId: last.id, offset: last.text.length),
      ),
    );
  }

  /// Focuses paragraph [paragraphId] at [logicalOffset], scrolling into view or
  /// scheduling an O(1) anchor jump if off screen.
  void focusParagraphAt(int paragraphId, int index, int logicalOffset) {
    final item = itemById(paragraphId);
    if (item == null) return;
    item.setLogicalCursor(logicalOffset);
    final ctx = item.context;
    final node = item.focusNode;
    if (ctx != null && ctx.mounted && node != null) {
      node.requestFocus();
      ensureContextVisible(ctx);
      return;
    }
    _setPendingFocus(paragraphId, index);
    notifyListeners();
  }

  /// Finds the nearest logical [DocPosition] for [globalPosition] among mounted
  /// paragraphs in O(visible) time.
  DocPosition? hitTestVisibleParagraphs(Offset globalPosition) {
    if (_mountedItems.isEmpty) return null;

    ParagraphItem? bestItem;
    Rect? bestRect;
    var bestVerticalDistance = double.infinity;
    var bestAbove = false;
    var minTop = double.infinity;
    var maxBottom = double.negativeInfinity;

    for (final item in _mountedItems) {
      if (item.isRemoved) continue;
      final rect = item.getGlobalEditableRect();
      if (rect == null) continue;

      if (rect.top < minTop) minTop = rect.top;
      if (rect.bottom > maxBottom) maxBottom = rect.bottom;

      if (globalPosition.dy >= rect.top && globalPosition.dy <= rect.bottom) {
        return item.hitTestGlobal(globalPosition);
      }

      final dist = globalPosition.dy < rect.top
          ? rect.top - globalPosition.dy
          : globalPosition.dy - rect.bottom;
      if (dist < bestVerticalDistance) {
        bestVerticalDistance = dist;
        bestItem = item;
        bestRect = rect;
        bestAbove = globalPosition.dy < rect.top;
      }
    }

    if (bestItem == null || bestRect == null) return null;
    if (globalPosition.dy < minTop) {
      return DocPosition(paragraphId: bestItem.id, offset: 0);
    }
    if (globalPosition.dy > maxBottom) {
      return DocPosition(
        paragraphId: bestItem.id,
        offset: bestItem.text.length,
      );
    }

    // Between two mounted paragraphs (vertical spacing gap): project horizontal
    // X onto the nearest edge of the closest paragraph rather than snapping to
    // offset 0 or end.
    final clampedY = bestAbove
        ? (bestRect.top + 1.0).clamp(bestRect.top, bestRect.bottom)
        : (bestRect.bottom - 1.0).clamp(bestRect.top, bestRect.bottom);
    return bestItem.hitTestGlobal(Offset(globalPosition.dx, clampedY)) ??
        DocPosition(
          paragraphId: bestItem.id,
          offset: bestAbove ? 0 : bestItem.text.length,
        );
  }

  // ---------------------------------------------------------------------------
  // Paragraph splitting and merging
  // ---------------------------------------------------------------------------

  /// Splits [item] into [parts] and schedules focus at [targetPartIndex] and
  /// [targetCursor].
  ///
  /// Pass `syncController: false` when calling synchronously from a
  /// [TextInputFormatter] that will return the updated first paragraph directly
  /// to [EditableText].
  void splitParagraph(
    ParagraphItem item,
    List<String> parts,
    int targetPartIndex,
    int targetCursor, {
    bool syncController = true,
  }) {
    if (item.isRemoved || parts.isEmpty) return;
    final index = indexOfId(item.id);
    if (index == null) return;
    clearCrossSelection();

    final clampedPartIndex = targetPartIndex.clamp(0, parts.length - 1);
    final clampedCursor = targetCursor.clamp(0, parts[clampedPartIndex].length);

    final firstSelection = clampedPartIndex == 0
        ? TextSelection.collapsed(offset: clampedCursor)
        : TextSelection.collapsed(offset: parts[0].length);
    if (syncController) {
      item.applyLogicalValue(parts[0], firstSelection);
    } else {
      item.cacheLogicalState(parts[0], firstSelection);
    }

    final newItems = <ParagraphItem>[];
    for (var offset = 0; offset < parts.length - 1; offset++) {
      final partIdx = offset + 1;
      final line = parts[partIdx];
      final sel = partIdx == clampedPartIndex
          ? TextSelection.collapsed(offset: clampedCursor)
          : const TextSelection.collapsed(offset: 0);
      newItems.add(
        ParagraphItem(
          id: _nextId++,
          hasSentinel: true,
          initialText: line,
          initialSelection: sel,
        ),
      );
    }

    if (newItems.isNotEmpty) {
      _paragraphs.insertAll(index + 1, newItems);
      _invalidateIndex();
    }

    final targetItem = clampedPartIndex == 0
        ? item
        : newItems[clampedPartIndex - 1];
    _setPendingFocus(targetItem.id, index + clampedPartIndex);
    notifyListeners();
    notifyContentEdited();
  }

  /// Merges [item] into the immediately preceding paragraph.
  void mergeWithPrevious(ParagraphItem item) {
    if (item.isRemoved) return;
    final index = indexOfId(item.id);
    if (index == null || index <= 0) return;
    clearCrossSelection();

    final previous = _paragraphs[index - 1];
    final prevText = previous.text;
    final itemText = item.text;
    final joinOffset = prevText.length;

    previous.applyLogicalValue(
      prevText + itemText,
      TextSelection.collapsed(offset: joinOffset),
    );

    if (_anchorId == item.id) {
      _anchorId = previous.id;
    }

    item.isRemoved = true;
    _paragraphs.removeAt(index);
    _invalidateIndex();

    _setPendingFocus(previous.id, index - 1);
    notifyListeners();
    notifyContentEdited();
  }

  /// Merges the paragraph immediately following [item] into [item], keeping
  /// the caret at the join point.
  void mergeWithNext(ParagraphItem item) {
    if (item.isRemoved) return;
    final index = indexOfId(item.id);
    if (index == null || index >= _paragraphs.length - 1) return;
    clearCrossSelection();

    final next = _paragraphs[index + 1];
    final currentText = item.text;
    final nextText = next.text;
    final joinOffset = currentText.length;

    item.applyLogicalValue(
      currentText + nextText,
      TextSelection.collapsed(offset: joinOffset),
    );

    if (_anchorId == next.id) {
      _anchorId = item.id;
    }

    next.isRemoved = true;
    _paragraphs.removeAt(index + 1);
    _invalidateIndex();

    _setPendingFocus(item.id, index);
    notifyListeners();
    notifyContentEdited();
  }

  /// Moves the caret to the start of the first paragraph in the document.
  void focusFirstParagraph() {
    if (_paragraphs.isEmpty) return;
    clearCrossSelection();
    final first = _paragraphs.first;
    first.setLogicalCursor(0);

    final firstContext = first.context;
    final firstFocusNode = first.focusNode;
    if (firstContext != null &&
        firstContext.mounted &&
        firstFocusNode != null) {
      firstFocusNode.requestFocus();
      first.showCaretOnScreen();
      return;
    }

    _setPendingFocus(first.id, 0);
    notifyListeners();
  }

  /// Moves the caret to the end of the last paragraph in the document.
  void focusLastParagraph() {
    if (_paragraphs.isEmpty) return;
    clearCrossSelection();
    final last = _paragraphs.last;
    last.moveCursorToEnd();

    final lastContext = last.context;
    final lastFocusNode = last.focusNode;
    if (lastContext != null && lastContext.mounted && lastFocusNode != null) {
      lastFocusNode.requestFocus();
      last.showCaretOnScreen();
      return;
    }

    _setPendingFocus(last.id, _paragraphs.length - 1);
    notifyListeners();
  }

  /// Clears any pending post-frame focus target.
  void clearPendingFocus() {
    pendingFocusId = null;
    pendingFocusIndex = null;
    pendingFocusGlobalX = null;
    pendingFocusFromTop = true;
  }
}
