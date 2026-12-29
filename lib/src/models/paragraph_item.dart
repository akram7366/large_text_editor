/// @docImport 'package:flutter/services.dart';
/// @docImport '../widgets/large_text_editor.dart';
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../utils/selection_geometry.dart';
import '../utils/sentinel_utils.dart';
import 'doc_selection.dart';

/// State container for a single paragraph in a [LargeTextEditor].
///
/// While off-screen, a paragraph holds only its plain [String] text and
/// [TextSelection]. Its [TextEditingController] and [FocusNode] are created
/// when mounted and disposed when scrolled out of view.
class ParagraphItem {
  /// Creates a paragraph item.
  ParagraphItem({
    required this.id,
    required this.hasSentinel,
    String initialText = '',
    TextSelection? initialSelection,
  }) : _text = initialText,
       _lastNotifiedText = initialText,
       _selection =
           initialSelection ??
           TextSelection.collapsed(offset: initialText.length);

  /// Stable identifier for this paragraph within its controller.
  final int id;

  /// Whether this paragraph prepends a zero-width sentinel character so soft
  /// keyboards report backspace at offset 0.
  final bool hasSentinel;

  String _text;
  String _lastNotifiedText;
  TextSelection _selection;

  /// Whether this paragraph has been removed from its parent controller.
  bool isRemoved = false;

  TextEditingController? _controller;
  FocusNode? _focusNode;
  BuildContext? _context;
  VoidCallback? _controllerListener;
  VoidCallback? _onTextEdited;
  VoidCallback? _onNativeSelectionChanged;
  bool Function()? _isCrossSelectionActive;
  bool _isSyncing = false;
  String? _pendingFormattedText;
  final Map<Object, _ParagraphOwnerBinding> _ownerBindings =
      <Object, _ParagraphOwnerBinding>{};
  Object? _activeOwner;

  /// Whether this paragraph currently has an attached controller and focus node.
  bool get isAttached => _controller != null && _focusNode != null;

  /// Active [TextEditingController] while this paragraph is mounted, or `null`.
  TextEditingController? get controller => _controller;

  /// Active [FocusNode] while this paragraph is mounted, or `null`.
  FocusNode? get focusNode => _focusNode;

  /// Active [BuildContext] while this paragraph is mounted, or `null`.
  BuildContext? get context => _context;

  /// Plain logical text of this paragraph without the leading sentinel.
  String get text {
    final pending = _pendingFormattedText;
    if (pending != null) return pending;
    final controller = _controller;
    if (controller == null) return _text;
    return stripSentinel(controller.text, hasSentinel);
  }

  /// Logical selection relative to [text].
  TextSelection get selection {
    if (_pendingFormattedText != null) return _selection;
    final controller = _controller;
    if (controller == null) return _selection;
    return toLogicalSelection(controller.value, hasSentinel);
  }

  /// Attaches a mounted widget [owner] and allocates [controller] and
  /// [focusNode] if needed.
  ///
  /// Ownership is reference-counted when [owner] is provided so a paragraph
  /// migrating between slivers during an anchor jump keeps its active
  /// [TextEditingController] and [FocusNode] alive until all owners detach.
  void attach({
    required BuildContext context,
    required FocusOnKeyEventCallback onKeyEvent,
    VoidCallback? onTextEdited,
    VoidCallback? onNativeSelectionChanged,
    bool Function()? isCrossSelectionActive,
    Object? owner,
  }) {
    if (owner != null) {
      _ownerBindings[owner] = _ParagraphOwnerBinding(
        context: context,
        onKeyEvent: onKeyEvent,
        onTextEdited: onTextEdited,
        onNativeSelectionChanged: onNativeSelectionChanged,
        isCrossSelectionActive: isCrossSelectionActive,
      );
      _activeOwner = owner;
    }
    _context = context;
    _onTextEdited = onTextEdited;
    _onNativeSelectionChanged = onNativeSelectionChanged;
    _isCrossSelectionActive = isCrossSelectionActive;
    if (_controller != null && _focusNode != null) {
      _focusNode!.onKeyEvent = onKeyEvent;
      return;
    }

    final rawText = hasSentinel ? '$kBackspaceSentinel$_text' : _text;
    final rawSelection = toRawSelection(
      _selection,
      hasSentinel,
      rawText.length,
    );

    final controller = TextEditingController.fromValue(
      TextEditingValue(text: rawText, selection: rawSelection),
    );

    void listener() {
      if (_isSyncing || isRemoved) return;
      _pendingFormattedText = null;
      final current = controller.value;

      // While cross-paragraph selection is active, an already-accepted
      // LongPressGestureRecognizer on the source TextField can keep emitting
      // selection updates mid-drag. Collapse them immediately so the native
      // TextField never paints a duplicate selection alongside the custom one.
      if ((_isCrossSelectionActive?.call() ?? false) &&
          current.selection.isValid &&
          !current.selection.isCollapsed) {
        final minOffset =
            hasSentinel && current.text.startsWith(kBackspaceSentinel) ? 1 : 0;
        final collapsedOffset = current.selection.extentOffset.clamp(
          minOffset,
          current.text.length,
        );
        _isSyncing = true;
        controller.value = current.copyWith(
          selection: TextSelection.collapsed(offset: collapsedOffset),
        );
        _isSyncing = false;
        hideNativeSelectionOverlay();
        return;
      }

      final isComposing =
          current.composing.isValid && !current.composing.isCollapsed;
      if (!isComposing &&
          hasSentinel &&
          current.text.startsWith(kBackspaceSentinel)) {
        final clamped = clampSentinelSelection(
          current.selection,
          current.text.length,
        );
        if (!identical(clamped, current.selection)) {
          _isSyncing = true;
          controller.value = current.copyWith(selection: clamped);
          _isSyncing = false;
        }
      }

      final logicalNow = stripSentinel(controller.text, hasSentinel);
      if (logicalNow != _lastNotifiedText) {
        _text = logicalNow;
        _lastNotifiedText = logicalNow;
        _onTextEdited?.call();
      }

      final latestSel = controller.selection;
      if (latestSel.isValid && !latestSel.isCollapsed) {
        _onNativeSelectionChanged?.call();
      }
    }

    _controllerListener = listener;
    controller.addListener(listener);

    _controller = controller;
    _focusNode = FocusNode(onKeyEvent: onKeyEvent);
  }

  /// Clears the cached [BuildContext] when the widget temporarily deactivates
  /// (e.g. during anchor jumps or sliver recycling before `dispose`).
  void clearContext({Object? owner}) {
    if (owner != null) {
      _ownerBindings[owner]?.context = null;
    }
    if (owner == null || identical(_activeOwner, owner)) {
      _context = null;
    }
  }

  /// Updates the mounted [BuildContext] and optional callbacks.
  void updateContext(
    BuildContext context, {
    VoidCallback? onTextEdited,
    VoidCallback? onNativeSelectionChanged,
    bool Function()? isCrossSelectionActive,
    Object? owner,
  }) {
    if (owner != null) {
      final binding = _ownerBindings[owner];
      if (binding != null) {
        binding.context = context;
        if (onTextEdited != null) {
          binding.onTextEdited = onTextEdited;
        }
        if (onNativeSelectionChanged != null) {
          binding.onNativeSelectionChanged = onNativeSelectionChanged;
        }
        if (isCrossSelectionActive != null) {
          binding.isCrossSelectionActive = isCrossSelectionActive;
        }
        _activeOwner = owner;
      }
      if (!identical(_activeOwner, owner)) {
        return;
      }
    }
    _context = context;
    if (onTextEdited != null) {
      _onTextEdited = onTextEdited;
    }
    if (onNativeSelectionChanged != null) {
      _onNativeSelectionChanged = onNativeSelectionChanged;
    }
    if (isCrossSelectionActive != null) {
      _isCrossSelectionActive = isCrossSelectionActive;
    }
  }

  /// Persists logical state and disposes the controller and focus node when
  /// scrolled off screen.
  void detach({Object? owner}) {
    if (owner != null) {
      _ownerBindings.remove(owner);
      if (identical(_activeOwner, owner)) {
        if (_ownerBindings.isEmpty) {
          _activeOwner = null;
          _context = null;
        } else {
          final fallbackOwner = _ownerBindings.keys.last;
          final binding = _ownerBindings[fallbackOwner]!;
          _activeOwner = fallbackOwner;
          _context = binding.context;
          _onTextEdited = binding.onTextEdited;
          _onNativeSelectionChanged = binding.onNativeSelectionChanged;
          _isCrossSelectionActive = binding.isCrossSelectionActive;
          _focusNode?.onKeyEvent = binding.onKeyEvent;
        }
      }
      if (_ownerBindings.isNotEmpty) {
        return;
      }
    } else {
      _ownerBindings.clear();
      _activeOwner = null;
    }

    _pendingFormattedText = null;
    final controller = _controller;
    if (controller != null) {
      if (!isRemoved) {
        _text = stripSentinel(controller.text, hasSentinel);
        _lastNotifiedText = _text;
        _selection = toLogicalSelection(controller.value, hasSentinel);
      }
      final listener = _controllerListener;
      if (listener != null) {
        controller.removeListener(listener);
        _controllerListener = null;
      }
      controller.dispose();
      _controller = null;
    }

    final focusNode = _focusNode;
    if (focusNode != null) {
      focusNode.dispose();
      _focusNode = null;
    }

    _onTextEdited = null;
    _onNativeSelectionChanged = null;
    _isCrossSelectionActive = null;
    _context = null;
  }

  /// Caches [logicalText] and [logicalSelection] from inside a
  /// [TextInputFormatter] without writing back into [controller].
  void cacheLogicalState(String logicalText, TextSelection logicalSelection) {
    _text = logicalText;
    _lastNotifiedText = logicalText;
    _selection = logicalSelection;
    final controller = _controller;
    if (controller != null &&
        stripSentinel(controller.text, hasSentinel) != logicalText) {
      _pendingFormattedText = logicalText;
    } else {
      _pendingFormattedText = null;
    }
  }

  /// Replaces this paragraph's logical text and selection programmatically.
  void applyLogicalValue(String logicalText, TextSelection logicalSelection) {
    _pendingFormattedText = null;
    _text = logicalText;
    _lastNotifiedText = logicalText;
    _selection = logicalSelection;

    final controller = _controller;
    if (controller == null) return;

    final rawText = hasSentinel
        ? '$kBackspaceSentinel$logicalText'
        : logicalText;
    final rawSelection = toRawSelection(
      logicalSelection,
      hasSentinel,
      rawText.length,
    );

    _isSyncing = true;
    controller.value = TextEditingValue(
      text: rawText,
      selection: rawSelection,
      composing: TextRange.empty,
    );
    _isSyncing = false;
  }

  /// Places the collapsed caret at [logicalOffset].
  void setLogicalCursor(
    int logicalOffset, {
    TextAffinity affinity = TextAffinity.downstream,
  }) {
    final currentText = text;
    final clamped = logicalOffset.clamp(0, currentText.length);
    final logicalSelection = TextSelection.collapsed(
      offset: clamped,
      affinity: affinity,
    );
    _text = currentText;
    _selection = logicalSelection;

    final controller = _controller;
    if (controller == null) return;

    final rawSelection = toRawSelection(
      logicalSelection,
      hasSentinel,
      controller.text.length,
    );
    if (controller.selection == rawSelection) return;

    _isSyncing = true;
    controller.value = controller.value.copyWith(
      selection: rawSelection,
      composing: TextRange.empty,
    );
    _isSyncing = false;
  }

  /// Collapses any active selection within this paragraph to its extent.
  void collapseSelection() {
    final currentSel = selection;
    if (currentSel.isCollapsed) return;
    setLogicalCursor(currentSel.extentOffset);
  }

  /// Moves the caret to the end of this paragraph.
  void moveCursorToEnd() {
    setLogicalCursor(text.length);
  }

  /// Returns the mounted [RenderEditable] for this paragraph, if laid out.
  RenderEditable? findRenderEditable() {
    final ctx = _context;
    if (ctx == null || !ctx.mounted) return null;
    final root = ctx.findRenderObject();
    if (root == null) return null;
    return searchRenderEditable(root);
  }

  /// Returns the mounted [EditableTextState] for this paragraph, if any.
  EditableTextState? findEditableTextState() {
    final ctx = _context;
    if (ctx == null || !ctx.mounted) return null;
    EditableTextState? found;
    void visit(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is EditableTextState) {
        found = element.state as EditableTextState;
        return;
      }
      element.visitChildren(visit);
    }

    ctx.visitChildElements(visit);
    return found;
  }

  /// Dismisses the native Flutter selection toolbar and handles for this field.
  void hideNativeSelectionOverlay() {
    findEditableTextState()?.hideToolbar(true);
  }

  /// Snapshots the current logical cursor/selection, clears any active IME
  /// composing range, hides native selection handles, and unfocuses this field.
  void dismissEditingSession() {
    _pendingFormattedText = null;
    final controller = _controller;
    if (controller != null) {
      if (!isRemoved) {
        _text = stripSentinel(controller.text, hasSentinel);
        _lastNotifiedText = _text;
        _selection = toLogicalSelection(controller.value, hasSentinel);
      }
      if (controller.value.composing.isValid &&
          !controller.value.composing.isCollapsed) {
        _isSyncing = true;
        controller.clearComposing();
        _isSyncing = false;
      }
    }
    hideNativeSelectionOverlay();
    final focusNode = _focusNode;
    if (focusNode != null && focusNode.hasFocus) {
      focusNode.unfocus();
    }
  }

  /// Returns the global bounding rectangle of this paragraph's editable area.
  Rect? getGlobalEditableRect() {
    final editable = findRenderEditable();
    if (editable == null || !editable.hasSize) return null;
    final topLeft = editable.localToGlobal(Offset.zero);
    return topLeft & editable.size;
  }

  /// Maps [globalPosition] to a logical [DocPosition] inside this paragraph.
  DocPosition? hitTestGlobal(Offset globalPosition) {
    final editable = findRenderEditable();
    if (editable == null || !editable.hasSize) return null;
    final rawPos = editable.getPositionForPoint(globalPosition);
    final rawText = _controller?.text ?? '';
    final logicalOffset = rawToLogicalOffset(
      rawPos.offset,
      rawText,
      hasSentinel,
      text.length,
    );
    return DocPosition(paragraphId: id, offset: logicalOffset);
  }

  /// Returns the global bottom-center caret coordinate for [logicalOffset].
  Offset? globalCaretBottomForLogicalOffset(int logicalOffset) {
    final editable = findRenderEditable();
    if (editable == null || !editable.hasSize) return null;
    final rawText = _controller?.text ?? '';
    final rawOffset = logicalToRawOffset(logicalOffset, rawText, hasSentinel);
    final caretRect = editable.getLocalRectForCaret(
      TextPosition(offset: rawOffset),
    );
    return editable.localToGlobal(caretRect.bottomCenter);
  }

  /// Returns the global center caret coordinate for [logicalOffset].
  Offset? globalCaretCenterForLogicalOffset(int logicalOffset) {
    final editable = findRenderEditable();
    if (editable == null || !editable.hasSize) return null;
    final rawText = _controller?.text ?? '';
    final rawOffset = logicalToRawOffset(logicalOffset, rawText, hasSentinel);
    final caretRect = editable.getLocalRectForCaret(
      TextPosition(offset: rawOffset),
    );
    return editable.localToGlobal(caretRect.center);
  }

  /// Steps one visual line up (`down: false`) or down (`down: true`) from
  /// [logicalOffset] within this paragraph.
  ///
  /// Projects onto [preferredGlobalX] when provided. Returns `null` if
  /// [logicalOffset] is already on the first or last visual line.
  TextPosition? verticalLineStepFromLogicalOffset(
    int logicalOffset, {
    required bool down,
    double? preferredGlobalX,
  }) {
    final logicalLength = text.length;
    if (logicalLength == 0) return null;
    final editable = findRenderEditable();
    if (editable == null || !editable.hasSize) return null;
    final rawText = _controller?.text ?? '';
    final rawOffset = logicalToRawOffset(logicalOffset, rawText, hasSentinel);
    final run = editable.startVerticalCaretMovement(
      TextPosition(offset: rawOffset),
    );
    final moved = down ? run.moveNext() : run.movePrevious();
    if (!moved) return null;

    var rawTarget = run.current;
    if (preferredGlobalX != null) {
      final lineY = editable
          .localToGlobal(editable.getLocalRectForCaret(run.current).center)
          .dy;
      rawTarget = editable.getPositionForPoint(Offset(preferredGlobalX, lineY));
    }

    final nextLogical = rawToLogicalOffset(
      rawTarget.offset,
      rawText,
      hasSentinel,
      logicalLength,
    );
    return TextPosition(offset: nextLogical, affinity: rawTarget.affinity);
  }

  /// Reveals the caret rectangle for [logicalOffset] within the enclosing
  /// [Scrollable].
  void showLogicalOffsetOnScreen(int logicalOffset) {
    final editable = findRenderEditable();
    if (editable == null || !editable.hasSize) return;
    final rawText = _controller?.text ?? '';
    final rawOffset = logicalToRawOffset(logicalOffset, rawText, hasSentinel);
    final caretRect = editable.getLocalRectForCaret(
      TextPosition(offset: rawOffset),
    );
    editable.showOnScreen(
      rect: const EdgeInsets.symmetric(vertical: 16).inflateRect(caretRect),
    );
  }

  /// Returns the global center coordinate of the current caret, if laid out.
  Offset? getGlobalCaretCenter() {
    final editable = findRenderEditable();
    final controller = _controller;
    if (editable == null || !editable.hasSize || controller == null) {
      return null;
    }
    final sel = controller.selection;
    if (!sel.isValid) return null;
    final caretRect = editable.getLocalRectForCaret(sel.extent);
    return editable.localToGlobal(caretRect.center);
  }

  /// Whether the current caret lies on the first visual line of this paragraph.
  bool isCaretOnFirstLine() {
    if (text.isEmpty) return true;
    final editable = findRenderEditable();
    final controller = _controller;
    if (editable == null || !editable.hasSize || controller == null) {
      return true;
    }
    final sel = controller.selection;
    if (!sel.isValid) return true;
    final run = editable.startVerticalCaretMovement(sel.extent);
    return !run.movePrevious();
  }

  /// Whether the current caret lies on the last visual line of this paragraph.
  bool isCaretOnLastLine() {
    if (text.isEmpty) return true;
    final editable = findRenderEditable();
    final controller = _controller;
    if (editable == null || !editable.hasSize || controller == null) {
      return true;
    }
    final sel = controller.selection;
    if (!sel.isValid) return true;
    final run = editable.startVerticalCaretMovement(sel.extent);
    return !run.moveNext();
  }

  /// Projects [globalX] onto the first ([fromTop] `true`) or last
  /// ([fromTop] `false`) visual line of this paragraph.
  TextPosition logicalPositionForGlobalX(
    double globalX, {
    required bool fromTop,
  }) {
    final logicalLength = text.length;
    if (logicalLength == 0) {
      return const TextPosition(offset: 0);
    }
    final editable = findRenderEditable();
    if (editable == null || !editable.hasSize) {
      return TextPosition(offset: fromTop ? 0 : logicalLength);
    }
    final lineHeight = editable.preferredLineHeight > 0
        ? editable.preferredLineHeight
        : 20.0;
    final localY = fromTop
        ? math.min(lineHeight * 0.5, editable.size.height * 0.5)
        : math.max(0.0, editable.size.height - lineHeight * 0.5);
    final globalY = editable.localToGlobal(Offset(0, localY)).dy;
    final rawPos = editable.getPositionForPoint(Offset(globalX, globalY));
    final rawText = _controller?.text ?? '';
    final logicalOffset = rawToLogicalOffset(
      rawPos.offset,
      rawText,
      hasSentinel,
      logicalLength,
    );
    return TextPosition(offset: logicalOffset, affinity: rawPos.affinity);
  }

  /// Reveals the current caret rectangle within the enclosing [Scrollable].
  void showCaretOnScreen() {
    final editable = findRenderEditable();
    final controller = _controller;
    if (editable == null || !editable.hasSize || controller == null) return;
    final sel = controller.selection;
    if (!sel.isValid) return;
    final caretRect = editable.getLocalRectForCaret(sel.extent);
    editable.showOnScreen(
      rect: const EdgeInsets.symmetric(vertical: 16).inflateRect(caretRect),
    );
  }

  /// Converts a logical character range `[start, end)` to a raw [TextSelection]
  /// matching [controller].
  TextSelection? rawSelectionForLogicalRange(int start, int end) {
    final rawText = _controller?.text ?? '';
    final rawStart = logicalToRawOffset(start, rawText, hasSentinel);
    final rawEnd = logicalToRawOffset(end, rawText, hasSentinel);
    if (rawStart == rawEnd) return null;
    return TextSelection(baseOffset: rawStart, extentOffset: rawEnd);
  }
}

class _ParagraphOwnerBinding {
  _ParagraphOwnerBinding({
    required this.context,
    required this.onKeyEvent,
    required this.onTextEdited,
    required this.onNativeSelectionChanged,
    required this.isCrossSelectionActive,
  });

  BuildContext? context;
  FocusOnKeyEventCallback onKeyEvent;
  VoidCallback? onTextEdited;
  VoidCallback? onNativeSelectionChanged;
  bool Function()? isCrossSelectionActive;
}
