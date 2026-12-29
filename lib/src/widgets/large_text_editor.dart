import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/large_text_editor_controller.dart';
import '../models/doc_selection.dart';
import '../models/paragraph_item.dart';
import '../models/toolbar_labels.dart';
import '../utils/platform_utils.dart';
import 'cross_selection_overlay.dart';
import 'paragraph_field.dart';

/// A virtualized multi-paragraph plain-text editor for large documents.
///
/// Each paragraph is mounted lazily inside a centered [CustomScrollView], so
/// only visible paragraphs allocate a [TextEditingController] and [FocusNode].
/// Supports O(1) anchor jumps via [LargeTextEditorController.jumpToParagraph],
/// cross-paragraph selection with RTL/LTR handles, keyboard navigation, and
/// optional per-paragraph BiDi detection.
class LargeTextEditor extends StatefulWidget {
  /// Creates a [LargeTextEditor].
  ///
  /// Either [controller] or [initialText] may be supplied, but not both.
  const LargeTextEditor({
    super.key,
    this.controller,
    this.initialText,
    this.scrollController,
    this.textDirection,
    this.autoDetectDirection = false,
    this.textAlign = TextAlign.start,
    this.style,
    this.hintText,
    this.hintStyle,
    this.cursorColor,
    this.selectionColor,
    this.selectionHandleColor,
    this.backgroundColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    this.paragraphSpacing = 0.0,
    this.bottomTapAreaHeight = 300.0,
    this.readOnly = false,
    this.autofocus = false,
    this.enableInteractiveSelection = true,
    this.promoteSingleParagraphSelection = true,
    this.autoScrollSpeed = 14.0,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.keyboardAppearance,
    this.physics,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
    this.toolbarLabels,
    this.toolbarDisplayMode = LargeTextToolbarDisplayMode.text,
    this.toolbarBackgroundColor,
    this.toolbarTextStyle,
    this.selectionToolbarBuilder,
    this.onShare,
    this.onChanged,
    this.onParagraphCountChanged,
    this.onSelectionChanged,
  }) : assert(
         controller == null || initialText == null,
         'Provide either controller or initialText, not both.',
       ),
       assert(autoScrollSpeed >= 0, 'autoScrollSpeed must be non-negative.'),
       assert(
         paragraphSpacing >= 0,
         'paragraphSpacing must be non-negative.',
       ),
       assert(
         bottomTapAreaHeight >= 0,
         'bottomTapAreaHeight must be non-negative.',
       );

  /// External controller for reading or mutating the document programmatically.
  ///
  /// When `null`, the widget creates and disposes an internal
  /// [LargeTextEditorController].
  final LargeTextEditorController? controller;

  /// Initial plain text used when [controller] is `null`.
  final String? initialText;

  /// External scroll controller for the underlying [CustomScrollView].
  final ScrollController? scrollController;

  /// Explicit base text direction (`TextDirection.rtl` or `TextDirection.ltr`).
  ///
  /// When `null`, inherits the ambient [Directionality]. Controls base editor
  /// layout, padding resolution, and default toolbar labels. When
  /// [autoDetectDirection] is `true`, individual paragraphs follow Android
  /// native `FIRSTSTRONG_LTR` per-paragraph direction detection.
  final TextDirection? textDirection;

  /// Whether each paragraph automatically detects its own RTL/LTR direction
  /// from its first strong directional character, matching Android native
  /// `FIRSTSTRONG_LTR` behavior (symbols and digits default to LTR until an
  /// RTL character is entered).
  ///
  /// Defaults to `false`.
  final bool autoDetectDirection;

  /// Horizontal alignment applied to each paragraph.
  final TextAlign textAlign;

  /// Text style applied to document paragraphs.
  ///
  /// Defaults to an 18px style using the active theme's `onSurface` color.
  final TextStyle? style;

  /// Placeholder text shown when the document has a single empty paragraph.
  final String? hintText;

  /// Style applied to [hintText].
  final TextStyle? hintStyle;

  /// Caret color for active paragraph editing.
  final Color? cursorColor;

  /// Highlight color for text selections.
  ///
  /// When `null`, resolves from [TextSelectionTheme], [DefaultSelectionStyle],
  /// or `Theme.of(context).colorScheme.primary`.
  final Color? selectionColor;

  /// Color of the draggable teardrop selection handles.
  ///
  /// When `null`, resolves from [TextSelectionTheme] or
  /// `Theme.of(context).colorScheme.primary`.
  final Color? selectionHandleColor;

  /// Optional background fill color for the editor viewport.
  final Color? backgroundColor;

  /// Padding surrounding the document content.
  final EdgeInsetsGeometry padding;

  /// Vertical spacing between consecutive paragraphs.
  final double paragraphSpacing;

  /// Height of the tappable empty area below the final paragraph that focuses
  /// the end of the document when tapped. Set to `0` to disable.
  final double bottomTapAreaHeight;

  /// Whether editing is disabled while keeping scrolling, selection, and
  /// copying enabled.
  final bool readOnly;

  /// Whether the first paragraph should automatically request focus on mount.
  final bool autofocus;

  /// Whether text selection and cross-paragraph selection are enabled.
  final bool enableInteractiveSelection;

  /// Whether lifting the finger after a single-paragraph selection (such as
  /// long-press or double-tap) immediately promotes to cross-paragraph handles.
  final bool promoteSingleParagraphSelection;

  /// Maximum edge auto-scroll speed in logical pixels per 16ms tick while
  /// dragging a cross-paragraph selection or selection handle near the top or
  /// bottom edge of the viewport.
  ///
  /// Defaults to `14.0`. Set to `0` to disable edge auto-scrolling.
  final double autoScrollSpeed;

  /// Soft keyboard capitalization behavior.
  final TextCapitalization textCapitalization;

  /// Whether to enable autocorrect while typing.
  final bool autocorrect;

  /// Whether to show keyboard suggestions while typing.
  final bool enableSuggestions;

  /// Brightness of the on-screen keyboard on iOS.
  final Brightness? keyboardAppearance;

  /// Scroll physics for the underlying [CustomScrollView].
  final ScrollPhysics? physics;

  /// Keyboard dismissal behavior when scrolling.
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  /// Labels for the floating cross-paragraph selection toolbar.
  ///
  /// When `null`, automatically selects [LargeTextEditorLabels.arabic] for RTL
  /// and [LargeTextEditorLabels.english] for LTR.
  final LargeTextEditorLabels? toolbarLabels;

  /// Display mode (`text`, `icons`, or `iconsAndText`) for buttons in the
  /// default floating cross-paragraph selection toolbar.
  ///
  /// Ignored when [selectionToolbarBuilder] is provided.
  final LargeTextToolbarDisplayMode toolbarDisplayMode;

  /// Background color of the default floating selection toolbar.
  final Color? toolbarBackgroundColor;

  /// Text style of buttons inside the default floating selection toolbar.
  final TextStyle? toolbarTextStyle;

  /// Custom builder replacing the default floating selection toolbar.
  final LargeTextSelectionToolbarBuilder? selectionToolbarBuilder;

  /// Optional callback invoked when the user taps the Share button in the
  /// floating selection toolbar.
  ///
  /// When `null`, the Share button is hidden. Provide a callback (for example
  /// delegating to `share_plus`) to display the Share button in both editable
  /// and [readOnly] modes.
  final ValueChanged<String>? onShare;

  /// Called whenever the full document text changes.
  ///
  /// Joining a large document into a single [String] on every keystroke is
  /// O(N). For very large documents, prefer reading
  /// [LargeTextEditorController.text] on save or with a debounce via
  /// [LargeTextEditorController.addContentListener].
  final ValueChanged<String>? onChanged;

  /// Called whenever the total number of paragraphs changes.
  final ValueChanged<int>? onParagraphCountChanged;

  /// Called whenever the active cross-paragraph selection changes.
  final ValueChanged<DocSelection?>? onSelectionChanged;

  @override
  State<LargeTextEditor> createState() => _LargeTextEditorState();
}

class _LargeTextEditorState extends State<LargeTextEditor>
    with WidgetsBindingObserver {
  LargeTextEditorController? _internalController;
  ScrollController? _internalScrollController;

  LargeTextEditorController get _controller =>
      widget.controller ?? _internalController!;

  ScrollController get _scrollController =>
      widget.scrollController ?? _internalScrollController!;

  final GlobalKey _editorStackKey = GlobalKey();
  late final FocusNode _selectionFocusNode;

  bool _focusCallbackScheduled = false;
  int _focusAnchorAttempts = 0;
  int _lastParagraphCount = 0;
  int _lastDocumentEpoch = 0;
  bool _dismissedKeyboardOnBackground = false;
  bool _didInitialAutofocus = false;
  double? _preferredCaretGlobalX;
  int _pageNavigationToken = 0;

  // Cross-paragraph pointer/handle drag and edge auto-scroll state.
  final ValueNotifier<bool> _isDraggingSelectionNotifier = ValueNotifier<bool>(
    false,
  );
  final Set<int> _downPointers = <int>{};
  int? _activePointerId;
  Offset? _pointerDownGlobal;
  bool _pointerMovedSignificantly = false;
  ParagraphItem? _dragSourceItem;
  bool _isDraggingCrossSelection = false;
  bool _isDraggingCustomHandle = false;
  bool _mobileWebPromotionScheduled = false;
  DocPosition? _dragFixedBase;
  Offset? _activeDragGlobalPos;
  Timer? _autoScrollTimer;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _internalController = LargeTextEditorController(
        initialText: widget.initialText ?? '',
      );
    }
    if (widget.scrollController == null) {
      _internalScrollController = ScrollController();
    }
    _selectionFocusNode = FocusNode(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _handleSelectionKeyEvent,
    );
    WidgetsBinding.instance.addObserver(this);
    _attachController(_controller);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _didInitialAutofocus = true;
      });
    }
  }

  void _attachController(LargeTextEditorController controller) {
    _lastParagraphCount = controller.paragraphCount;
    _lastDocumentEpoch = controller.documentEpoch;
    controller.addListener(_onControllerChanged);
    controller.addContentListener(_onContentEdited);
    controller.isCrossSelectionActive.addListener(
      _onCrossSelectionActiveChanged,
    );
    controller.crossSelectionNotifier.addListener(_onSelectionNotifierChanged);
    _syncSelectionFocusAbility();
    if (controller.pendingFocusId != null) {
      _schedulePendingFocus();
    }
    if (controller.isCrossSelectionActive.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            identical(_controller, controller) &&
            controller.isCrossSelectionActive.value &&
            !_selectionFocusNode.hasFocus) {
          _selectionFocusNode.requestFocus();
        }
      });
    }
  }

  void _detachController(LargeTextEditorController controller) {
    controller.crossSelectionNotifier.removeListener(
      _onSelectionNotifierChanged,
    );
    controller.isCrossSelectionActive.removeListener(
      _onCrossSelectionActiveChanged,
    );
    controller.removeContentListener(_onContentEdited);
    controller.removeListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant LargeTextEditor oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.controller != widget.controller) {
      final oldCtrl = oldWidget.controller ?? _internalController!;
      _detachController(oldCtrl);
      _stopAutoScroll();
      _resetPointerDragState();
      _isDraggingCustomHandle = false;
      _downPointers.clear();
      _focusAnchorAttempts = 0;
      _pageNavigationToken++;
      _preferredCaretGlobalX = null;

      if (widget.controller == null) {
        _internalController ??= LargeTextEditorController(
          initialText: widget.initialText ?? '',
        );
      } else {
        final obsoleteController = _internalController;
        _internalController = null;
        if (obsoleteController != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            obsoleteController.dispose();
          });
        }
      }
      _attachController(_controller);
    }

    if (oldWidget.scrollController != widget.scrollController) {
      if (widget.scrollController == null) {
        _internalScrollController ??= ScrollController();
      } else {
        final obsoleteScrollController = _internalScrollController;
        _internalScrollController = null;
        if (obsoleteScrollController != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            obsoleteScrollController.dispose();
          });
        }
      }
    }

    if (!oldWidget.autofocus && widget.autofocus && !_didInitialAutofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _didInitialAutofocus = true;
      });
    }

    if (oldWidget.enableInteractiveSelection &&
        !widget.enableInteractiveSelection) {
      _stopAutoScroll();
      _resetPointerDragState();
      _isDraggingCustomHandle = false;
      _downPointers.clear();
      _controller.clearCrossSelection();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopAutoScroll();
    _detachController(_controller);
    _internalController?.dispose();
    _selectionFocusNode.dispose();
    _internalScrollController?.dispose();
    _isDraggingSelectionNotifier.dispose();
    super.dispose();
  }

  bool get _hasFocusedParagraph {
    for (final item in _controller.mountedItems) {
      if (!item.isRemoved &&
          item.isAttached &&
          (item.focusNode?.hasFocus ?? false)) {
        return true;
      }
    }
    return false;
  }

  void _dismissActiveKeyboardSession() {
    var hadActiveParagraphFocus = false;
    for (final item in List<ParagraphItem>.of(_controller.mountedItems)) {
      if (item.isRemoved || !item.isAttached) continue;
      if (item.focusNode?.hasFocus ?? false) {
        hadActiveParagraphFocus = true;
        item.dismissEditingSession();
      }
    }
    if (hadActiveParagraphFocus) {
      ContextMenuController.removeAny();
      _controller.clearPendingFocus();
      _dismissedKeyboardOnBackground = true;
      unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _stopAutoScroll();
        _isDraggingCustomHandle = false;
        _downPointers.clear();
        _resetPointerDragState();
        _dismissActiveKeyboardSession();
      case AppLifecycleState.resumed:
        if (_dismissedKeyboardOnBackground) {
          _dismissedKeyboardOnBackground = false;
          if (!_hasFocusedParagraph) {
            unawaited(
              SystemChannels.textInput.invokeMethod<void>('TextInput.hide'),
            );
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _hasFocusedParagraph) return;
            final bottomInset = View.maybeOf(context)?.viewInsets.bottom ?? 0.0;
            if (bottomInset > 0.0) {
              setState(() {});
            }
          });
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _onControllerChanged() {
    _pageNavigationToken++;
    if (_controller.documentEpoch != _lastDocumentEpoch) {
      _lastDocumentEpoch = _controller.documentEpoch;
      if (_scrollController.hasClients &&
          _scrollController.positions.length == 1) {
        final pos = _scrollController.position;
        final target = 0.0.clamp(pos.minScrollExtent, pos.maxScrollExtent);
        if ((pos.pixels - target).abs() > 0.5) {
          _scrollController.jumpTo(target);
        }
      }
    }
    if (_controller.pendingFocusId != null) {
      _schedulePendingFocus();
    }
    final count = _controller.paragraphCount;
    if (count != _lastParagraphCount) {
      _lastParagraphCount = count;
      widget.onParagraphCountChanged?.call(count);
    }
  }

  void _onContentEdited() {
    _preferredCaretGlobalX = null;
    final callback = widget.onChanged;
    if (callback != null) {
      callback(_controller.text);
    }
  }

  void _syncSelectionFocusAbility() {
    final active = _controller.isCrossSelectionActive.value;
    if (_selectionFocusNode.canRequestFocus != active) {
      _selectionFocusNode.canRequestFocus = active;
    }
  }

  void _onCrossSelectionActiveChanged() {
    _syncSelectionFocusAbility();
    if (_controller.isCrossSelectionActive.value) {
      _selectionFocusNode.requestFocus();
    } else {
      _isDraggingCustomHandle = false;
      _setDraggingCrossSelection(false);
      _dragFixedBase = null;
      _activeDragGlobalPos = null;
      _stopAutoScroll();
      if (_selectionFocusNode.hasPrimaryFocus) {
        _selectionFocusNode.unfocus();
      }
    }
  }

  void _onSelectionNotifierChanged() {
    widget.onSelectionChanged?.call(_controller.crossSelection);
  }

  static bool _isPrimaryShortcutPressed(HardwareKeyboard hw) {
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      return hw.isMetaPressed && !hw.isControlPressed && !hw.isAltPressed;
    }
    return hw.isControlPressed && !hw.isMetaPressed && !hw.isAltPressed;
  }

  static bool _isPrintableCharacter(String ch) {
    if (ch.isEmpty) return false;
    final codeUnit = ch.codeUnitAt(0);
    return codeUnit >= 0x20 && codeUnit != 0x7F;
  }

  KeyEventResult _handleSelectionKeyEvent(FocusNode node, KeyEvent event) {
    if (_controller.crossSelection == null) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    final hw = HardwareKeyboard.instance;
    final hasShift = hw.isShiftPressed;
    final hasAlt = hw.isAltPressed;
    final hasPrimaryShortcut = _isPrimaryShortcutPressed(hw);
    final hasAnyShortcutModifier = hw.isControlPressed || hw.isMetaPressed;

    final isVerticalNavKey =
        !hasAnyShortcutModifier &&
        !hasAlt &&
        (key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown ||
            key == LogicalKeyboardKey.pageUp ||
            key == LogicalKeyboardKey.pageDown);
    if (!isVerticalNavKey && !_isModifierOnlyKey(key)) {
      _clearPreferredCaretX();
    }

    if (key == LogicalKeyboardKey.escape) {
      final norm = _controller.getNormalizedCrossSelection();
      _controller.clearCrossSelection();
      if (norm != null) {
        _controller.focusParagraphAt(
          norm.end.paragraphId,
          norm.endIndex,
          norm.end.offset,
        );
      }
      return KeyEventResult.handled;
    }

    if (hasPrimaryShortcut && !hasShift && key == LogicalKeyboardKey.keyC) {
      unawaited(_controller.copyCrossSelection());
      return KeyEventResult.handled;
    }

    if (hasPrimaryShortcut && !hasShift && key == LogicalKeyboardKey.keyA) {
      _controller.selectAll();
      return KeyEventResult.handled;
    }

    // Document boundary shortcuts: Ctrl+Home / Ctrl+End (and Cmd+Up/Down on
    // macOS), both plain (collapse & jump) and Shift (extend selection).
    if (!hasAlt) {
      final isDocStart =
          (hasPrimaryShortcut && key == LogicalKeyboardKey.home) ||
          (defaultTargetPlatform == TargetPlatform.macOS &&
              hasPrimaryShortcut &&
              key == LogicalKeyboardKey.arrowUp);
      if (isDocStart) {
        _clearPreferredCaretX();
        if (hasShift) {
          _extendActiveSelectionToDocumentBoundary(toEnd: false);
        } else {
          _controller.focusFirstParagraph();
        }
        return KeyEventResult.handled;
      }

      final isDocEnd =
          (hasPrimaryShortcut && key == LogicalKeyboardKey.end) ||
          (defaultTargetPlatform == TargetPlatform.macOS &&
              hasPrimaryShortcut &&
              key == LogicalKeyboardKey.arrowDown);
      if (isDocEnd) {
        _clearPreferredCaretX();
        if (hasShift) {
          _extendActiveSelectionToDocumentBoundary(toEnd: true);
        } else {
          _controller.focusLastParagraph();
        }
        return KeyEventResult.handled;
      }
    }

    // Home / End without Ctrl/Meta: jump/extend to start or end of paragraph.
    if (!hasAnyShortcutModifier &&
        !hasAlt &&
        (key == LogicalKeyboardKey.home || key == LogicalKeyboardKey.end)) {
      final toEnd = key == LogicalKeyboardKey.end;
      if (hasShift) {
        _extendActiveSelectionToParagraphEdge(toEnd: toEnd);
      } else {
        final norm = _controller.getNormalizedCrossSelection();
        _controller.clearCrossSelection();
        if (norm != null) {
          final targetPos = toEnd ? norm.end : norm.start;
          final targetIdx = toEnd ? norm.endIndex : norm.startIndex;
          final targetItem = _controller.paragraphs[targetIdx];
          _controller.focusParagraphAt(
            targetPos.paragraphId,
            targetIdx,
            toEnd ? targetItem.text.length : 0,
          );
        }
      }
      return KeyEventResult.handled;
    }

    // PageUp / PageDown (plain collapses & scrolls; Shift extends selection).
    if (!hasAnyShortcutModifier &&
        !hasAlt &&
        (key == LogicalKeyboardKey.pageUp ||
            key == LogicalKeyboardKey.pageDown)) {
      final forward = key == LogicalKeyboardKey.pageDown;
      if (hasShift) {
        _extendActiveSelectionByPage(forward: forward);
      } else {
        final norm = _controller.getNormalizedCrossSelection();
        _controller.clearCrossSelection();
        final anchorItem = norm != null
            ? _controller.itemById(
                forward ? norm.end.paragraphId : norm.start.paragraphId,
              )
            : null;
        if (anchorItem != null) {
          _navigatePage(anchorItem, forward: forward);
        } else if (forward) {
          _controller.focusLastParagraph();
        } else {
          _controller.focusFirstParagraph();
        }
      }
      return KeyEventResult.handled;
    }

    // ArrowUp / ArrowDown (plain collapses to start/end; Shift extends by line).
    if (!hasAnyShortcutModifier &&
        !hasAlt &&
        (key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown)) {
      final down = key == LogicalKeyboardKey.arrowDown;
      if (hasShift) {
        _extendActiveSelectionVertical(down: down);
      } else {
        final norm = _controller.getNormalizedCrossSelection();
        _controller.clearCrossSelection();
        if (norm != null) {
          final targetPos = down ? norm.end : norm.start;
          final targetIdx = down ? norm.endIndex : norm.startIndex;
          _controller.focusParagraphAt(
            targetPos.paragraphId,
            targetIdx,
            targetPos.offset,
          );
        }
      }
      return KeyEventResult.handled;
    }

    // ArrowLeft / ArrowRight (plain collapses to start/end; Shift extends by
    // grapheme or word when Ctrl/Alt is held).
    if (!hw.isMetaPressed &&
        (key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowRight)) {
      final forward = key == LogicalKeyboardKey.arrowRight;
      if (hasShift) {
        final byWord =
            hw.isControlPressed ||
            (defaultTargetPlatform == TargetPlatform.macOS && hasAlt);
        _extendActiveSelectionHorizontal(forward: forward, byWord: byWord);
      } else if (!hasAlt) {
        final norm = _controller.getNormalizedCrossSelection();
        _controller.clearCrossSelection();
        if (norm != null) {
          final targetPos = forward ? norm.end : norm.start;
          final targetIdx = forward ? norm.endIndex : norm.startIndex;
          _controller.focusParagraphAt(
            targetPos.paragraphId,
            targetIdx,
            targetPos.offset,
          );
        }
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }

    if (widget.readOnly) {
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      _controller.deleteCrossSelection();
      return KeyEventResult.handled;
    }

    if (hasPrimaryShortcut && !hasShift && key == LogicalKeyboardKey.keyX) {
      unawaited(_controller.cutCrossSelection());
      return KeyEventResult.handled;
    }

    if (hasPrimaryShortcut && !hasShift && key == LogicalKeyboardKey.keyV) {
      unawaited(_controller.pasteCrossSelection());
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _controller.replaceCrossSelection('\n');
      return KeyEventResult.handled;
    }

    final isAltGr =
        defaultTargetPlatform != TargetPlatform.macOS &&
        hw.isControlPressed &&
        hasAlt &&
        !hw.isMetaPressed;
    final hasBlockingModifier = !isAltGr && (hasAnyShortcutModifier || hasAlt);
    final ch = event.character;
    if (!hasBlockingModifier && ch != null && _isPrintableCharacter(ch)) {
      _controller.replaceCrossSelection(ch);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _schedulePendingFocus() {
    if (_focusCallbackScheduled) return;
    _focusCallbackScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusCallbackScheduled = false;
      if (!mounted) return;
      _handlePendingFocus();
    });
  }

  void _handlePendingFocus() {
    final targetId = _controller.pendingFocusId;
    if (targetId == null) return;

    var targetIndex = _controller.pendingFocusIndex;
    if (targetIndex == null ||
        targetIndex < 0 ||
        targetIndex >= _controller.paragraphs.length ||
        _controller.paragraphs[targetIndex].id != targetId) {
      targetIndex = _controller.indexOfId(targetId);
    }

    if (targetIndex == null) {
      _controller.clearPendingFocus();
      _focusAnchorAttempts = 0;
      return;
    }

    final targetItem = _controller.paragraphs[targetIndex];
    final targetContext = targetItem.context;
    final targetFocusNode = targetItem.focusNode;

    if (targetContext != null &&
        targetContext.mounted &&
        targetFocusNode != null) {
      final targetGlobalX = _controller.pendingFocusGlobalX;
      if (targetGlobalX != null) {
        final pos = targetItem.logicalPositionForGlobalX(
          targetGlobalX,
          fromTop: _controller.pendingFocusFromTop,
        );
        targetItem.setLogicalCursor(pos.offset, affinity: pos.affinity);
      }
      targetFocusNode.requestFocus();
      targetItem.showCaretOnScreen();
      _controller.clearPendingFocus();
      _focusAnchorAttempts = 0;
      return;
    }

    // O(1) direct jump to the target paragraph without laying out intermediates.
    if (_focusAnchorAttempts < 2) {
      _focusAnchorAttempts++;
      if (_scrollController.hasClients &&
          _scrollController.position.pixels != 0) {
        _scrollController.jumpTo(0);
      }
      _controller.setAnchorId(targetItem.id);
      _schedulePendingFocus();
      return;
    }

    _controller.clearPendingFocus();
    _focusAnchorAttempts = 0;
  }

  // ---------------------------------------------------------------------------
  // Cross-paragraph keyboard navigation
  // ---------------------------------------------------------------------------

  void _clearPreferredCaretX() {
    _preferredCaretGlobalX = null;
  }

  static bool _isModifierOnlyKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight ||
        key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight ||
        key == LogicalKeyboardKey.metaLeft ||
        key == LogicalKeyboardKey.metaRight ||
        key == LogicalKeyboardKey.altLeft ||
        key == LogicalKeyboardKey.altRight;
  }

  static int _nextGraphemeOffset(String text, int offset) {
    if (offset >= text.length) return text.length;
    final range = CharacterRange.at(text, offset);
    if (range.moveNext()) {
      return range.stringBeforeLength + range.current.length;
    }
    return text.length;
  }

  static int _previousGraphemeOffset(String text, int offset) {
    if (offset <= 0) return 0;
    final range = CharacterRange.at(text, offset);
    if (range.moveBack()) {
      return range.stringBeforeLength;
    }
    return 0;
  }

  static bool _isWhitespaceCodeUnit(int codeUnit) {
    return codeUnit == 0x20 ||
        codeUnit == 0x09 ||
        codeUnit == 0x0A ||
        codeUnit == 0x0D ||
        codeUnit == 0x00A0;
  }

  static int _stepWordOffset(String text, int offset, {required bool forward}) {
    final len = text.length;
    if (forward) {
      var i = offset.clamp(0, len);
      while (i < len && _isWhitespaceCodeUnit(text.codeUnitAt(i))) {
        i++;
      }
      while (i < len && !_isWhitespaceCodeUnit(text.codeUnitAt(i))) {
        i++;
      }
      return i;
    }
    var i = offset.clamp(0, len);
    while (i > 0 && _isWhitespaceCodeUnit(text.codeUnitAt(i - 1))) {
      i--;
    }
    while (i > 0 && !_isWhitespaceCodeUnit(text.codeUnitAt(i - 1))) {
      i--;
    }
    return i;
  }

  void _ensureDocPositionVisible(DocPosition pos) {
    final item = _controller.itemById(pos.paragraphId);
    if (item == null || item.isRemoved) return;
    if (item.isAttached && item.findRenderEditable() != null) {
      item.showLogicalOffsetOnScreen(pos.offset);
      return;
    }
    // Off-screen paragraph: jump O(1) anchor so the newly selected extent is
    // immediately visible.
    if (_scrollController.hasClients &&
        _scrollController.position.pixels != 0) {
      _scrollController.jumpTo(0);
    }
    _controller.setAnchorId(item.id);
  }

  void _applyKeyboardCrossSelection({
    required DocPosition base,
    required DocPosition extent,
  }) {
    if (base == extent) {
      _controller.clearCrossSelection();
      final idx = _controller.indexOfId(base.paragraphId);
      if (idx != null) {
        _controller.focusParagraphAt(base.paragraphId, idx, base.offset);
      }
      return;
    }

    if (_controller.crossSelection == null) {
      ContextMenuController.removeAny();
      for (final mountedItem in _controller.mountedItems) {
        mountedItem.hideNativeSelectionOverlay();
        mountedItem.collapseSelection();
      }
    }

    _controller.setCrossSelection(DocSelection(base: base, extent: extent));
    _ensureDocPositionVisible(extent);
  }

  bool _extendSelectionFromParagraphVertical(
    ParagraphItem item, {
    required bool down,
  }) {
    final index = _controller.indexOfId(item.id);
    if (index == null) return false;

    final caretCenter = item.getGlobalCaretCenter();
    if (_preferredCaretGlobalX == null && caretCenter != null) {
      _preferredCaretGlobalX = caretCenter.dx;
    }

    final atEdge = down ? item.isCaretOnLastLine() : item.isCaretOnFirstLine();
    if (!atEdge) {
      return false;
    }

    final targetIndex = down ? index + 1 : index - 1;
    if (targetIndex < 0 || targetIndex >= _controller.paragraphCount) {
      return false;
    }

    final logicalSel = item.selection;
    final base = DocPosition(
      paragraphId: item.id,
      offset: logicalSel.baseOffset.clamp(0, item.text.length),
    );
    final targetItem = _controller.paragraphs[targetIndex];
    final targetX = _preferredCaretGlobalX ?? caretCenter?.dx;
    final int extentOffset;
    if (targetItem.isAttached &&
        targetItem.findRenderEditable() != null &&
        targetX != null) {
      extentOffset = targetItem
          .logicalPositionForGlobalX(targetX, fromTop: down)
          .offset;
    } else {
      extentOffset = down ? 0 : targetItem.text.length;
    }

    _applyKeyboardCrossSelection(
      base: base,
      extent: DocPosition(paragraphId: targetItem.id, offset: extentOffset),
    );
    return true;
  }

  bool _extendSelectionFromParagraphHorizontal(
    ParagraphItem item, {
    required bool forward,
  }) {
    final index = _controller.indexOfId(item.id);
    if (index == null) return false;

    final targetIndex = forward ? index + 1 : index - 1;
    if (targetIndex < 0 || targetIndex >= _controller.paragraphCount) {
      return false;
    }

    final logicalSel = item.selection;
    final base = DocPosition(
      paragraphId: item.id,
      offset: logicalSel.baseOffset.clamp(0, item.text.length),
    );
    final targetItem = _controller.paragraphs[targetIndex];
    final extent = DocPosition(
      paragraphId: targetItem.id,
      offset: forward ? 0 : targetItem.text.length,
    );

    _applyKeyboardCrossSelection(base: base, extent: extent);
    return true;
  }

  void _extendSelectionFromParagraphToDocumentBoundary(
    ParagraphItem item, {
    required bool toEnd,
  }) {
    if (_controller.paragraphs.isEmpty) return;
    _clearPreferredCaretX();
    final logicalSel = item.selection;
    final base = DocPosition(
      paragraphId: item.id,
      offset: logicalSel.baseOffset.clamp(0, item.text.length),
    );
    final targetItem = toEnd
        ? _controller.paragraphs.last
        : _controller.paragraphs.first;
    final extent = DocPosition(
      paragraphId: targetItem.id,
      offset: toEnd ? targetItem.text.length : 0,
    );
    _applyKeyboardCrossSelection(base: base, extent: extent);
  }

  void _extendSelectionFromParagraphByPage(
    ParagraphItem item, {
    required bool forward,
  }) {
    final logicalSel = item.selection;
    final base = DocPosition(
      paragraphId: item.id,
      offset: logicalSel.baseOffset.clamp(0, item.text.length),
    );
    _extendSelectionByPageWithBase(
      base: base,
      anchorItem: item,
      anchorLogicalOffset: logicalSel.extentOffset.clamp(0, item.text.length),
      forward: forward,
    );
  }

  void _extendActiveSelectionVertical({required bool down}) {
    final sel = _controller.crossSelection;
    if (sel == null) return;
    final extentIndex = _controller.indexOfId(sel.extent.paragraphId);
    if (extentIndex == null) return;
    final extentItem = _controller.paragraphs[extentIndex];

    final extentCenter = extentItem.globalCaretCenterForLogicalOffset(
      sel.extent.offset,
    );
    if (_preferredCaretGlobalX == null && extentCenter != null) {
      _preferredCaretGlobalX = extentCenter.dx;
    }
    final targetX = _preferredCaretGlobalX ?? extentCenter?.dx;

    // 1) Try moving one visual line within the current extent paragraph first.
    final intraStep = extentItem.verticalLineStepFromLogicalOffset(
      sel.extent.offset,
      down: down,
      preferredGlobalX: targetX,
    );
    if (intraStep != null) {
      _applyKeyboardCrossSelection(
        base: sel.base,
        extent: DocPosition(
          paragraphId: extentItem.id,
          offset: intraStep.offset,
        ),
      );
      return;
    }

    // 2) Cross into the previous/next paragraph.
    final targetIndex = down ? extentIndex + 1 : extentIndex - 1;
    if (targetIndex < 0) {
      _applyKeyboardCrossSelection(
        base: sel.base,
        extent: DocPosition(paragraphId: extentItem.id, offset: 0),
      );
      return;
    }
    if (targetIndex >= _controller.paragraphCount) {
      _applyKeyboardCrossSelection(
        base: sel.base,
        extent: DocPosition(
          paragraphId: extentItem.id,
          offset: extentItem.text.length,
        ),
      );
      return;
    }

    final targetItem = _controller.paragraphs[targetIndex];
    final int nextOffset;
    if (targetItem.isAttached &&
        targetItem.findRenderEditable() != null &&
        targetX != null) {
      nextOffset = targetItem
          .logicalPositionForGlobalX(targetX, fromTop: down)
          .offset;
    } else {
      nextOffset = down ? 0 : targetItem.text.length;
    }

    _applyKeyboardCrossSelection(
      base: sel.base,
      extent: DocPosition(paragraphId: targetItem.id, offset: nextOffset),
    );
  }

  void _extendActiveSelectionHorizontal({
    required bool forward,
    required bool byWord,
  }) {
    final sel = _controller.crossSelection;
    if (sel == null) return;
    final extentIndex = _controller.indexOfId(sel.extent.paragraphId);
    if (extentIndex == null) return;
    final extentItem = _controller.paragraphs[extentIndex];
    final text = extentItem.text;
    final offset = sel.extent.offset.clamp(0, text.length);

    if (forward) {
      if (offset < text.length) {
        final nextOffset = byWord
            ? _stepWordOffset(text, offset, forward: true)
            : _nextGraphemeOffset(text, offset);
        _applyKeyboardCrossSelection(
          base: sel.base,
          extent: DocPosition(paragraphId: extentItem.id, offset: nextOffset),
        );
        return;
      }
      if (extentIndex < _controller.paragraphCount - 1) {
        final nextItem = _controller.paragraphs[extentIndex + 1];
        _applyKeyboardCrossSelection(
          base: sel.base,
          extent: DocPosition(paragraphId: nextItem.id, offset: 0),
        );
      }
      return;
    }

    if (offset > 0) {
      final prevOffset = byWord
          ? _stepWordOffset(text, offset, forward: false)
          : _previousGraphemeOffset(text, offset);
      _applyKeyboardCrossSelection(
        base: sel.base,
        extent: DocPosition(paragraphId: extentItem.id, offset: prevOffset),
      );
      return;
    }
    if (extentIndex > 0) {
      final prevItem = _controller.paragraphs[extentIndex - 1];
      _applyKeyboardCrossSelection(
        base: sel.base,
        extent: DocPosition(
          paragraphId: prevItem.id,
          offset: prevItem.text.length,
        ),
      );
    }
  }

  void _extendActiveSelectionToDocumentBoundary({required bool toEnd}) {
    final sel = _controller.crossSelection;
    if (sel == null || _controller.paragraphs.isEmpty) return;
    final targetItem = toEnd
        ? _controller.paragraphs.last
        : _controller.paragraphs.first;
    _applyKeyboardCrossSelection(
      base: sel.base,
      extent: DocPosition(
        paragraphId: targetItem.id,
        offset: toEnd ? targetItem.text.length : 0,
      ),
    );
  }

  void _extendActiveSelectionToParagraphEdge({required bool toEnd}) {
    final sel = _controller.crossSelection;
    if (sel == null) return;
    final extentItem = _controller.itemById(sel.extent.paragraphId);
    if (extentItem == null) return;
    _applyKeyboardCrossSelection(
      base: sel.base,
      extent: DocPosition(
        paragraphId: extentItem.id,
        offset: toEnd ? extentItem.text.length : 0,
      ),
    );
  }

  void _extendActiveSelectionByPage({required bool forward}) {
    final sel = _controller.crossSelection;
    if (sel == null) return;
    final extentItem = _controller.itemById(sel.extent.paragraphId);
    if (extentItem == null) return;
    _extendSelectionByPageWithBase(
      base: sel.base,
      anchorItem: extentItem,
      anchorLogicalOffset: sel.extent.offset.clamp(0, extentItem.text.length),
      forward: forward,
    );
  }

  void _extendSelectionByPageWithBase({
    required DocPosition base,
    required ParagraphItem anchorItem,
    required int anchorLogicalOffset,
    required bool forward,
  }) {
    if (!_scrollController.hasClients) {
      if (_controller.paragraphs.isEmpty) return;
      final boundaryItem = forward
          ? _controller.paragraphs.last
          : _controller.paragraphs.first;
      _applyKeyboardCrossSelection(
        base: base,
        extent: DocPosition(
          paragraphId: boundaryItem.id,
          offset: forward ? boundaryItem.text.length : 0,
        ),
      );
      return;
    }

    final pos = _scrollController.position;
    final stackBox =
        _editorStackKey.currentContext?.findRenderObject() as RenderBox?;
    final hasStack = stackBox != null && stackBox.hasSize;
    final stackTop = hasStack ? stackBox.localToGlobal(Offset.zero).dy : 0.0;
    final stackHeight = hasStack ? stackBox.size.height : pos.viewportDimension;
    final viewportHeight = pos.viewportDimension > 0
        ? pos.viewportDimension
        : stackHeight;
    final lineHeight =
        anchorItem.findRenderEditable()?.preferredLineHeight ?? 24.0;
    final pageStep = math.max(lineHeight, viewportHeight - lineHeight);

    final caretCenter = anchorItem.globalCaretCenterForLogicalOffset(
      anchorLogicalOffset,
    );
    final targetGlobalX = _preferredCaretGlobalX ?? caretCenter?.dx;
    if (targetGlobalX != null) {
      _preferredCaretGlobalX = targetGlobalX;
    }

    final currentPixels = pos.pixels;
    final minExtent = pos.minScrollExtent;
    final maxExtent = pos.maxScrollExtent;
    final targetPixels = forward
        ? math.min(currentPixels + pageStep, maxExtent)
        : math.max(currentPixels - pageStep, minExtent);

    if ((targetPixels - currentPixels).abs() < 0.5) {
      final boundaryItem = forward
          ? _controller.paragraphs.last
          : _controller.paragraphs.first;
      _applyKeyboardCrossSelection(
        base: base,
        extent: DocPosition(
          paragraphId: boundaryItem.id,
          offset: forward ? boundaryItem.text.length : 0,
        ),
      );
      return;
    }

    final rawTargetY = caretCenter?.dy ?? (stackTop + stackHeight * 0.5);
    final minY = stackTop + math.min(lineHeight * 0.5, stackHeight * 0.5);
    final maxY = stackTop + math.max(0.0, stackHeight - lineHeight * 0.5);
    final targetGlobalY = rawTargetY.clamp(minY, maxY);
    final fallbackX = hasStack
        ? stackBox.localToGlobal(Offset(stackBox.size.width * 0.5, 0)).dx
        : 0.0;
    final hitX = targetGlobalX ?? fallbackX;
    final reachedBoundary = forward
        ? (maxExtent - targetPixels).abs() < 0.5
        : (targetPixels - minExtent).abs() < 0.5;

    _scrollController.jumpTo(targetPixels);

    final token = ++_pageNavigationToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || token != _pageNavigationToken) return;
      final hit = _controller.hitTestVisibleParagraphs(
        Offset(hitX, targetGlobalY),
      );
      if (hit == null) return;
      if (reachedBoundary &&
          hit.paragraphId == anchorItem.id &&
          hit.offset == anchorLogicalOffset) {
        final boundaryItem = forward
            ? _controller.paragraphs.last
            : _controller.paragraphs.first;
        _applyKeyboardCrossSelection(
          base: base,
          extent: DocPosition(
            paragraphId: boundaryItem.id,
            offset: forward ? boundaryItem.text.length : 0,
          ),
        );
        return;
      }
      _applyKeyboardCrossSelection(base: base, extent: hit);
    });
  }

  bool _navigateVertical(ParagraphItem item, {required bool down}) {
    final index = _controller.indexOfId(item.id);
    if (index == null) return false;

    final caretCenter = item.getGlobalCaretCenter();
    if (_preferredCaretGlobalX == null && caretCenter != null) {
      _preferredCaretGlobalX = caretCenter.dx;
    }

    final atEdge = down ? item.isCaretOnLastLine() : item.isCaretOnFirstLine();
    if (!atEdge) {
      return false;
    }

    final targetIndex = down ? index + 1 : index - 1;
    if (targetIndex < 0 || targetIndex >= _controller.paragraphCount) {
      return false;
    }

    final targetItem = _controller.paragraphs[targetIndex];
    final targetX = _preferredCaretGlobalX ?? caretCenter?.dx;
    final targetContext = targetItem.context;
    final targetFocusNode = targetItem.focusNode;

    if (targetContext != null &&
        targetContext.mounted &&
        targetFocusNode != null) {
      if (targetX != null) {
        final pos = targetItem.logicalPositionForGlobalX(
          targetX,
          fromTop: down,
        );
        targetItem.setLogicalCursor(pos.offset, affinity: pos.affinity);
      } else {
        targetItem.setLogicalCursor(down ? 0 : targetItem.text.length);
      }
      targetFocusNode.requestFocus();
      targetItem.showCaretOnScreen();
      return true;
    }

    targetItem.setLogicalCursor(down ? 0 : targetItem.text.length);
    _controller.pendingFocusId = targetItem.id;
    _controller.pendingFocusIndex = targetIndex;
    _controller.pendingFocusGlobalX = targetX;
    _controller.pendingFocusFromTop = down;
    _schedulePendingFocus();
    return true;
  }

  bool _navigateHorizontal(ParagraphItem item, {required bool forward}) {
    final index = _controller.indexOfId(item.id);
    if (index == null) return false;

    final targetIndex = forward ? index + 1 : index - 1;
    if (targetIndex < 0 || targetIndex >= _controller.paragraphCount) {
      return false;
    }

    final targetItem = _controller.paragraphs[targetIndex];
    final targetOffset = forward ? 0 : targetItem.text.length;
    targetItem.setLogicalCursor(targetOffset);

    final targetContext = targetItem.context;
    final targetFocusNode = targetItem.focusNode;
    if (targetContext != null &&
        targetContext.mounted &&
        targetFocusNode != null) {
      targetFocusNode.requestFocus();
      targetItem.showCaretOnScreen();
      return true;
    }

    _controller.pendingFocusId = targetItem.id;
    _controller.pendingFocusIndex = targetIndex;
    _controller.pendingFocusGlobalX = null;
    _controller.pendingFocusFromTop = true;
    _schedulePendingFocus();
    return true;
  }

  void _navigateDocumentBoundary({required bool toEnd}) {
    _clearPreferredCaretX();
    if (toEnd) {
      _controller.focusLastParagraph();
    } else {
      _controller.focusFirstParagraph();
    }
  }

  void _navigatePage(ParagraphItem item, {required bool forward}) {
    if (!_scrollController.hasClients) {
      _navigateDocumentBoundary(toEnd: forward);
      return;
    }

    final pos = _scrollController.position;
    final stackBox =
        _editorStackKey.currentContext?.findRenderObject() as RenderBox?;
    final hasStack = stackBox != null && stackBox.hasSize;
    final stackTop = hasStack ? stackBox.localToGlobal(Offset.zero).dy : 0.0;
    final stackHeight = hasStack ? stackBox.size.height : pos.viewportDimension;
    final viewportHeight = pos.viewportDimension > 0
        ? pos.viewportDimension
        : stackHeight;
    final lineHeight = item.findRenderEditable()?.preferredLineHeight ?? 24.0;
    final pageStep = math.max(lineHeight, viewportHeight - lineHeight);

    final caretCenter = item.getGlobalCaretCenter();
    final targetGlobalX = _preferredCaretGlobalX ?? caretCenter?.dx;
    if (targetGlobalX != null) {
      _preferredCaretGlobalX = targetGlobalX;
    }

    final currentPixels = pos.pixels;
    final minExtent = pos.minScrollExtent;
    final maxExtent = pos.maxScrollExtent;
    final targetPixels = forward
        ? math.min(currentPixels + pageStep, maxExtent)
        : math.max(currentPixels - pageStep, minExtent);

    if ((targetPixels - currentPixels).abs() < 0.5) {
      if (forward) {
        _controller.focusLastParagraph();
      } else {
        _controller.focusFirstParagraph();
      }
      return;
    }

    final rawTargetY = caretCenter?.dy ?? (stackTop + stackHeight * 0.5);
    final minY = stackTop + math.min(lineHeight * 0.5, stackHeight * 0.5);
    final maxY = stackTop + math.max(0.0, stackHeight - lineHeight * 0.5);
    final targetGlobalY = rawTargetY.clamp(minY, maxY);
    final fallbackX = hasStack
        ? stackBox.localToGlobal(Offset(stackBox.size.width * 0.5, 0)).dx
        : 0.0;
    final hitX = targetGlobalX ?? fallbackX;
    final previousOffset = item.selection.baseOffset;
    final reachedBoundary = forward
        ? (maxExtent - targetPixels).abs() < 0.5
        : (targetPixels - minExtent).abs() < 0.5;

    _scrollController.jumpTo(targetPixels);

    final token = ++_pageNavigationToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || token != _pageNavigationToken) return;
      final hit = _controller.hitTestVisibleParagraphs(
        Offset(hitX, targetGlobalY),
      );
      if (hit == null) return;
      if (reachedBoundary &&
          hit.paragraphId == item.id &&
          hit.offset == previousOffset) {
        if (forward) {
          _controller.focusLastParagraph();
        } else {
          _controller.focusFirstParagraph();
        }
        return;
      }
      final hitItem = _controller.itemById(hit.paragraphId);
      if (hitItem == null || hitItem.isRemoved) return;
      hitItem.setLogicalCursor(hit.offset);
      final hitFocusNode = hitItem.focusNode;
      if (hitFocusNode != null) {
        hitFocusNode.requestFocus();
        hitItem.showCaretOnScreen();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Cross-paragraph pointer gestures, handle dragging, and edge auto-scrolling
  // ---------------------------------------------------------------------------

  ParagraphItem? _findSelectedParagraph() {
    ParagraphItem? fallback;
    for (final item in _controller.mountedItems) {
      if (item.isRemoved || !item.isAttached) continue;
      if (item.selection.isCollapsed) continue;
      if (item.focusNode?.hasFocus ?? false) {
        return item;
      }
      fallback ??= item;
    }
    return fallback;
  }

  void _onParagraphNativeSelectionChanged(ParagraphItem item) {
    if (!isMobileWebPlatform ||
        !mounted ||
        !widget.enableInteractiveSelection ||
        !widget.promoteSingleParagraphSelection ||
        _controller.crossSelection != null ||
        _isDraggingCustomHandle ||
        _downPointers.isNotEmpty ||
        HardwareKeyboard.instance.isShiftPressed) {
      return;
    }
    if (_mobileWebPromotionScheduled) return;
    _mobileWebPromotionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mobileWebPromotionScheduled = false;
      _promoteSingleParagraphSelectionIfNeeded();
    });
  }

  void _promoteSingleParagraphSelectionIfNeeded() {
    if (!mounted ||
        !widget.enableInteractiveSelection ||
        !widget.promoteSingleParagraphSelection ||
        _controller.crossSelection != null ||
        _downPointers.isNotEmpty ||
        _isDraggingCustomHandle) {
      return;
    }
    final selected = _findSelectedParagraph();
    if (selected == null) return;
    _promoteSingleParagraphSelection(selected);
  }

  void _suppressNativeSelectionOverlays() {
    if (!mounted || _controller.crossSelection == null) return;
    ContextMenuController.removeAny();
    for (final item in _controller.mountedItems) {
      item.hideNativeSelectionOverlay();
      item.collapseSelection();
    }
    _syncSelectionFocusAbility();
    if (!_selectionFocusNode.hasFocus) {
      _selectionFocusNode.requestFocus();
    }
  }

  void _promoteSingleParagraphSelection(ParagraphItem source) {
    if (source.isRemoved || !source.isAttached) return;
    final sel = source.selection;
    if (sel.isCollapsed) return;

    final len = source.text.length;
    final start = sel.start.clamp(0, len);
    final end = sel.end.clamp(0, len);
    if (start == end) return;

    ContextMenuController.removeAny();
    for (final item in _controller.mountedItems) {
      item.hideNativeSelectionOverlay();
      item.collapseSelection();
    }
    _controller.setCrossSelection(
      DocSelection(
        base: DocPosition(paragraphId: source.id, offset: start),
        extent: DocPosition(paragraphId: source.id, offset: end),
      ),
    );
    if (isMobileWebPlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _suppressNativeSelectionOverlays();
      });
    }
  }

  void _setDraggingCrossSelection(bool value) {
    _isDraggingCrossSelection = value;
    if (_isDraggingSelectionNotifier.value != value) {
      _isDraggingSelectionNotifier.value = value;
    }
  }

  void _resetPointerDragState() {
    _activePointerId = null;
    _pointerDownGlobal = null;
    _pointerMovedSignificantly = false;
    _dragSourceItem = null;
    _setDraggingCrossSelection(false);
    if (!_isDraggingCustomHandle) {
      _dragFixedBase = null;
      _activeDragGlobalPos = null;
      _stopAutoScroll();
    }
  }

  void _onEditorPointerDown(PointerDownEvent event) {
    _preferredCaretGlobalX = null;
    if (!widget.enableInteractiveSelection || _isDraggingCustomHandle) return;
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryMouseButton) {
      return;
    }
    _downPointers.add(event.pointer);
    if (_activePointerId != null) return;
    _activePointerId = event.pointer;
    _pointerDownGlobal = event.position;
    _pointerMovedSignificantly = false;
    _setDraggingCrossSelection(false);
    _dragFixedBase = null;
    _dragSourceItem = _controller.crossSelection == null
        ? _findSelectedParagraph()
        : null;
  }

  void _onEditorPointerMove(PointerMoveEvent event) {
    if (!widget.enableInteractiveSelection ||
        _isDraggingCustomHandle ||
        event.pointer != _activePointerId) {
      return;
    }
    final downGlobal = _pointerDownGlobal;
    if (downGlobal == null) return;

    if ((event.position - downGlobal).distance > 8) {
      _pointerMovedSignificantly = true;
    }

    if (_isDraggingCrossSelection) {
      _activeDragGlobalPos = event.position;
      final fixedBase = _dragFixedBase;
      if (fixedBase != null) {
        final hit = _controller.hitTestVisibleParagraphs(event.position);
        if (hit != null) {
          _controller.setCrossSelection(
            DocSelection(base: fixedBase, extent: hit),
          );
        }
      }
      _suppressNativeSelectionOverlays();
      _updateAutoScroll(event.position);
      return;
    }

    if (_controller.crossSelection != null) return;

    // 1) Promote drag from a selected paragraph when crossing its bounds.
    final source = _dragSourceItem ?? _findSelectedParagraph();
    if (source != null &&
        !source.isRemoved &&
        source.isAttached &&
        !source.selection.isCollapsed) {
      final sourceRect = source.getGlobalEditableRect();
      final sourceIndex = _controller.indexOfId(source.id);
      if (sourceRect != null && sourceIndex != null) {
        final dy = event.position.dy;
        final movedEnough = (event.position - downGlobal).distance > 12;
        final crossedDown = dy > sourceRect.bottom + 10;
        final crossedUp = dy < sourceRect.top - 10;

        if (movedEnough && (crossedDown || crossedUp)) {
          final hit = _controller.hitTestVisibleParagraphs(event.position);
          if (hit != null && hit.paragraphId != source.id) {
            final sel = source.selection;
            final base = crossedDown
                ? DocPosition(paragraphId: source.id, offset: sel.start)
                : DocPosition(paragraphId: source.id, offset: sel.end);
            ContextMenuController.removeAny();
            for (final item in _controller.mountedItems) {
              item.hideNativeSelectionOverlay();
              item.collapseSelection();
            }
            _dragFixedBase = base;
            _setDraggingCrossSelection(true);
            _activeDragGlobalPos = event.position;
            _controller.setCrossSelection(
              DocSelection(base: base, extent: hit),
            );
            _updateAutoScroll(event.position);
            return;
          }
        }
      }
    }

    // 2) Direct mouse drag across multiple paragraphs.
    if (event.kind == PointerDeviceKind.mouse &&
        (event.buttons & kPrimaryMouseButton) != 0 &&
        (event.position - downGlobal).distance > 8) {
      final startHit = _controller.hitTestVisibleParagraphs(downGlobal);
      final curHit = _controller.hitTestVisibleParagraphs(event.position);
      if (startHit != null &&
          curHit != null &&
          startHit.paragraphId != curHit.paragraphId) {
        ContextMenuController.removeAny();
        for (final item in _controller.mountedItems) {
          item.hideNativeSelectionOverlay();
          item.collapseSelection();
        }
        _dragFixedBase = startHit;
        _setDraggingCrossSelection(true);
        _activeDragGlobalPos = event.position;
        _controller.setCrossSelection(
          DocSelection(base: startHit, extent: curHit),
        );
        _updateAutoScroll(event.position);
      }
    }
  }

  void _onEditorPointerUpOrCancel(PointerEvent event) {
    _downPointers.remove(event.pointer);
    if (event.pointer != _activePointerId) return;
    if (_isDraggingCustomHandle) {
      _resetPointerDragState();
      return;
    }

    final wasTap = !_pointerMovedSignificantly && !_isDraggingCrossSelection;
    final hadCrossSelection = _controller.crossSelection != null;
    if (wasTap && event is PointerUpEvent && hadCrossSelection) {
      final hit = _controller.hitTestVisibleParagraphs(event.position);
      _controller.clearCrossSelection();
      if (hit != null) {
        final idx = _controller.indexOfId(hit.paragraphId);
        if (idx != null) {
          _controller.focusParagraphAt(hit.paragraphId, idx, hit.offset);
        }
      }
    }

    final wasDraggingCrossSelection = _isDraggingCrossSelection;
    final shouldPromoteOnPointerUp =
        widget.enableInteractiveSelection &&
        widget.promoteSingleParagraphSelection &&
        (event is PointerUpEvent ||
            (isMobileWebPlatform && event is PointerCancelEvent)) &&
        !hadCrossSelection &&
        !wasDraggingCrossSelection &&
        _downPointers.isEmpty;

    _resetPointerDragState();

    if (wasDraggingCrossSelection) {
      final norm = _controller.getNormalizedCrossSelection();
      if (norm != null && norm.isCollapsed) {
        _controller.clearCrossSelection();
        _controller.focusParagraphAt(
          norm.start.paragraphId,
          norm.startIndex,
          norm.start.offset,
        );
      } else {
        // Ensure any late onLongPressEnd / onDragSelectionEnd callbacks from the
        // source TextField cannot re-open native selection highlights or menus.
        scheduleMicrotask(_suppressNativeSelectionOverlays);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _suppressNativeSelectionOverlays();
        });
      }
    } else if (shouldPromoteOnPointerUp) {
      scheduleMicrotask(_promoteSingleParagraphSelectionIfNeeded);
      if (isMobileWebPlatform) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _promoteSingleParagraphSelectionIfNeeded();
        });
      }
    }
  }

  void _beginCustomHandleDrag({required bool isStartHandle}) {
    final norm = _controller.getNormalizedCrossSelection();
    if (norm == null) return;
    _isDraggingCustomHandle = true;
    _dragFixedBase = isStartHandle ? norm.end : norm.start;
  }

  void _updateCustomHandleDrag(Offset globalPosition) {
    final fixedBase = _dragFixedBase;
    if (!_isDraggingCustomHandle || fixedBase == null) return;
    _activeDragGlobalPos = globalPosition;
    final hit = _controller.hitTestVisibleParagraphs(globalPosition);
    if (hit != null) {
      _controller.setCrossSelection(DocSelection(base: fixedBase, extent: hit));
    }
    _updateAutoScroll(globalPosition);
  }

  void _endCustomHandleDrag() {
    _isDraggingCustomHandle = false;
    _dragFixedBase = null;
    _activeDragGlobalPos = null;
    _stopAutoScroll();
    if (!mounted) return;

    final norm = _controller.getNormalizedCrossSelection();
    if (norm != null && norm.isCollapsed) {
      _controller.clearCrossSelection();
      _controller.focusParagraphAt(
        norm.start.paragraphId,
        norm.startIndex,
        norm.start.offset,
      );
    }
  }

  void _updateAutoScroll(Offset globalPos) {
    if (widget.autoScrollSpeed <= 0) {
      _stopAutoScroll();
      return;
    }
    final stackBox =
        _editorStackKey.currentContext?.findRenderObject() as RenderBox?;
    if (stackBox == null || !stackBox.hasSize) return;
    final local = stackBox.globalToLocal(globalPos);
    const edgeThreshold = 56.0;
    final nearTop = local.dy < edgeThreshold;
    final nearBottom = local.dy > stackBox.size.height - edgeThreshold;

    if (!nearTop && !nearBottom) {
      _stopAutoScroll();
      return;
    }

    _autoScrollTimer ??= Timer.periodic(
      const Duration(milliseconds: 16),
      (_) => _performAutoScrollTick(),
    );
  }

  void _performAutoScrollTick() {
    final speed = widget.autoScrollSpeed;
    if (!mounted ||
        speed <= 0 ||
        (!_isDraggingCustomHandle && !_isDraggingCrossSelection) ||
        !_scrollController.hasClients ||
        _scrollController.positions.length != 1) {
      _stopAutoScroll();
      return;
    }
    final dragGlobal = _activeDragGlobalPos;
    final stackBox =
        _editorStackKey.currentContext?.findRenderObject() as RenderBox?;
    if (dragGlobal == null || stackBox == null || !stackBox.hasSize) {
      _stopAutoScroll();
      return;
    }

    final local = stackBox.globalToLocal(dragGlobal);
    const edgeThreshold = 56.0;
    double delta = 0;

    if (local.dy < edgeThreshold) {
      final strength = ((edgeThreshold - local.dy) / edgeThreshold).clamp(
        0.2,
        1.0,
      );
      delta = -speed * strength;
    } else if (local.dy > stackBox.size.height - edgeThreshold) {
      final strength =
          ((local.dy - (stackBox.size.height - edgeThreshold)) / edgeThreshold)
              .clamp(0.2, 1.0);
      delta = speed * strength;
    } else {
      _stopAutoScroll();
      return;
    }

    final pos = _scrollController.position;
    final nextOffset = (pos.pixels + delta).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    if ((nextOffset - pos.pixels).abs() < 0.1) return;

    _scrollController.jumpTo(nextOffset);
    final fixedBase = _dragFixedBase;
    if (fixedBase != null) {
      final hit = _controller.hitTestVisibleParagraphs(dragGlobal);
      if (hit != null) {
        _controller.setCrossSelection(
          DocSelection(base: fixedBase, extent: hit),
        );
      }
    }
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
  }

  Widget _buildParagraph(
    int index,
    int count, {
    required TextStyle effectiveStyle,
    required TextStyle effectiveHintStyle,
    required Color effectiveCursorColor,
  }) {
    final item = _controller.paragraphs[index];
    return ParagraphField(
      key: ValueKey<int>(item.id),
      controller: _controller,
      item: item,
      allowPlaceholder: count == 1,
      style: effectiveStyle,
      hintText: widget.hintText,
      hintStyle: effectiveHintStyle,
      textAlign: widget.textAlign,
      cursorColor: effectiveCursorColor,
      selectionColor: widget.selectionColor,
      paragraphSpacing: widget.paragraphSpacing,
      readOnly: widget.readOnly,
      autofocus: widget.autofocus && !_didInitialAutofocus && index == 0,
      enableInteractiveSelection: widget.enableInteractiveSelection,
      promoteSingleParagraphSelection: widget.promoteSingleParagraphSelection,
      autoDetectDirection: widget.autoDetectDirection,
      textCapitalization: widget.textCapitalization,
      autocorrect: widget.autocorrect,
      enableSuggestions: widget.enableSuggestions,
      keyboardAppearance: widget.keyboardAppearance,
      onTextEdited: _controller.notifyContentEdited,
      onNativeSelectionChanged: () => _onParagraphNativeSelectionChanged(item),
      onSplit: (parts, targetPartIndex, targetCursor) {
        _controller.splitParagraph(
          item,
          parts,
          targetPartIndex,
          targetCursor,
          syncController: false,
        );
      },
      onBackspaceAtStart: () {
        _controller.mergeWithPrevious(item);
      },
      onDeleteAtEnd: () {
        _controller.mergeWithNext(item);
      },
      onNavigateVertical: _navigateVertical,
      onNavigateHorizontal: _navigateHorizontal,
      onNavigateDocumentBoundary: _navigateDocumentBoundary,
      onNavigatePage: _navigatePage,
      onExtendSelectionVertical: _extendSelectionFromParagraphVertical,
      onExtendSelectionHorizontal: _extendSelectionFromParagraphHorizontal,
      onExtendSelectionToDocumentBoundary:
          _extendSelectionFromParagraphToDocumentBoundary,
      onExtendSelectionPage: _extendSelectionFromParagraphByPage,
      onClearPreferredCaretX: _clearPreferredCaretX,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveDirection =
        widget.textDirection ??
        Directionality.maybeOf(context) ??
        TextDirection.ltr;
    final resolvedPadding = widget.padding.resolve(effectiveDirection);
    final effectiveLabels =
        widget.toolbarLabels ??
        LargeTextEditorLabels.forDirection(effectiveDirection);

    final effectiveStyle =
        widget.style ??
        TextStyle(
          color: theme.colorScheme.onSurface,
          fontSize: 18,
          height: 28 / 18,
        );
    final effectiveHintStyle =
        widget.hintStyle ?? effectiveStyle.copyWith(color: theme.hintColor);
    final effectiveCursorColor =
        widget.cursorColor ??
        TextSelectionTheme.of(context).cursorColor ??
        theme.colorScheme.primary;

    Widget content = Focus(
      focusNode: _selectionFocusNode,
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final count = _controller.paragraphCount;
          final anchorIndex = _controller.anchorIndex;
          final hasBottomTapArea = widget.bottomTapAreaHeight > 0;
          final bottomItemCount =
              (count - anchorIndex) + (hasBottomTapArea ? 1 : 0);

          return Stack(
            key: _editorStackKey,
            children: [
              Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: _onEditorPointerDown,
                onPointerMove: _onEditorPointerMove,
                onPointerUp: _onEditorPointerUpOrCancel,
                onPointerCancel: _onEditorPointerUpOrCancel,
                child: CustomScrollView(
                  controller: _scrollController,
                  center: LargeTextEditorKeys.centerSliver,
                  physics: widget.physics,
                  keyboardDismissBehavior: widget.keyboardDismissBehavior,
                  slivers: [
                    if (anchorIndex > 0)
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          resolvedPadding.left,
                          resolvedPadding.top,
                          resolvedPadding.right,
                          0,
                        ),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, reverseIndex) {
                              final paragraphIndex =
                                  anchorIndex - 1 - reverseIndex;
                              return _buildParagraph(
                                paragraphIndex,
                                count,
                                effectiveStyle: effectiveStyle,
                                effectiveHintStyle: effectiveHintStyle,
                                effectiveCursorColor: effectiveCursorColor,
                              );
                            },
                            childCount: anchorIndex,
                            findChildIndexCallback: (Key key) {
                              if (key is! ValueKey<int>) return null;
                              final pIndex = _controller.indexOfId(key.value);
                              final currentAnchor = _controller.anchorIndex;
                              if (pIndex == null || pIndex >= currentAnchor) {
                                return null;
                              }
                              return currentAnchor - 1 - pIndex;
                            },
                          ),
                        ),
                      ),
                    SliverPadding(
                      key: LargeTextEditorKeys.centerSliver,
                      padding: EdgeInsets.fromLTRB(
                        resolvedPadding.left,
                        anchorIndex == 0 ? resolvedPadding.top : 0,
                        resolvedPadding.right,
                        resolvedPadding.bottom,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, offset) {
                            final paragraphIndex = anchorIndex + offset;
                            if (hasBottomTapArea && paragraphIndex == count) {
                              return GestureDetector(
                                key: LargeTextEditorKeys.bottomTapArea,
                                behavior: HitTestBehavior.opaque,
                                onTap: _controller.focusLastParagraph,
                                child: SizedBox(
                                  width: double.infinity,
                                  height: widget.bottomTapAreaHeight,
                                ),
                              );
                            }
                            return _buildParagraph(
                              paragraphIndex,
                              count,
                              effectiveStyle: effectiveStyle,
                              effectiveHintStyle: effectiveHintStyle,
                              effectiveCursorColor: effectiveCursorColor,
                            );
                          },
                          childCount: bottomItemCount,
                          findChildIndexCallback: (Key key) {
                            final currentAnchor = _controller.anchorIndex;
                            if (key is ValueKey<int>) {
                              final pIndex = _controller.indexOfId(key.value);
                              if (pIndex == null || pIndex < currentAnchor) {
                                return null;
                              }
                              return pIndex - currentAnchor;
                            }
                            if (hasBottomTapArea &&
                                key == LargeTextEditorKeys.bottomTapArea) {
                              return _controller.paragraphCount - currentAnchor;
                            }
                            return null;
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.enableInteractiveSelection)
                CrossSelectionOverlay(
                  stackKey: _editorStackKey,
                  controller: _controller,
                  scrollController: _scrollController,
                  isDraggingSelection: _isDraggingSelectionNotifier,
                  labels: effectiveLabels,
                  readOnly: widget.readOnly,
                  autoDetectDirection: widget.autoDetectDirection,
                  selectionHandleColor: widget.selectionHandleColor,
                  toolbarDisplayMode: widget.toolbarDisplayMode,
                  toolbarBackgroundColor: widget.toolbarBackgroundColor,
                  toolbarTextStyle: widget.toolbarTextStyle,
                  toolbarBuilder: widget.selectionToolbarBuilder,
                  onShare: widget.onShare,
                  onHandleDragStart: _beginCustomHandleDrag,
                  onHandleDragUpdate: _updateCustomHandleDrag,
                  onHandleDragEnd: _endCustomHandleDrag,
                ),
            ],
          );
        },
      ),
    );

    if (widget.selectionColor != null || widget.selectionHandleColor != null) {
      content = TextSelectionTheme(
        data: TextSelectionTheme.of(context).copyWith(
          selectionColor: widget.selectionColor,
          selectionHandleColor: widget.selectionHandleColor,
        ),
        child: content,
      );
    }

    if (widget.backgroundColor != null) {
      content = ColoredBox(color: widget.backgroundColor!, child: content);
    }

    if (widget.textDirection != null) {
      content = Directionality(
        textDirection: widget.textDirection!,
        child: content,
      );
    }

    return content;
  }
}
