/// @docImport 'large_text_editor.dart';
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/large_text_editor_controller.dart';
import '../models/doc_selection.dart';
import '../models/paragraph_item.dart';
import '../utils/bidi_utils.dart';
import '../utils/paragraph_input_formatter.dart';
import '../utils/platform_utils.dart';
import '../utils/selection_geometry.dart';
import 'selection_painters.dart';

/// Editable widget backing a single virtualized paragraph in a
/// [LargeTextEditor].
class ParagraphField extends StatefulWidget {
  /// Creates a paragraph field.
  const ParagraphField({
    super.key,
    required this.controller,
    required this.item,
    required this.allowPlaceholder,
    required this.onSplit,
    required this.onBackspaceAtStart,
    this.onDeleteAtEnd,
    this.onNavigateVertical,
    this.onNavigateHorizontal,
    this.onNavigateDocumentBoundary,
    this.onNavigatePage,
    this.onExtendSelectionVertical,
    this.onExtendSelectionHorizontal,
    this.onExtendSelectionToDocumentBoundary,
    this.onExtendSelectionPage,
    this.onClearPreferredCaretX,
    this.style,
    this.hintText,
    this.hintStyle,
    this.textAlign = TextAlign.start,
    this.cursorColor,
    this.selectionColor,
    this.paragraphSpacing = 4.0,
    this.readOnly = false,
    this.autofocus = false,
    this.enableInteractiveSelection = true,
    this.promoteSingleParagraphSelection = false,
    this.autoDetectDirection = false,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.keyboardAppearance,
    this.onTextEdited,
    this.onNativeSelectionChanged,
  });

  /// Controller owning this paragraph.
  final LargeTextEditorController controller;

  /// Logical paragraph data backing this field.
  final ParagraphItem item;

  /// Whether [hintText] may be displayed (typically when the document has only
  /// one paragraph).
  final bool allowPlaceholder;

  /// Invoked when Enter or multi-line paste splits this paragraph.
  final SplitParagraphCallback onSplit;

  /// Invoked when Backspace at the start of this paragraph requests a merge.
  final VoidCallback onBackspaceAtStart;

  /// Invoked when Delete at the end of this paragraph requests merging the next
  /// paragraph into this one.
  final VoidCallback? onDeleteAtEnd;

  /// Invoked on ArrowUp (`down: false`) or ArrowDown (`down: true`) when the
  /// caret is collapsed; returns `true` if focus crossed to another paragraph.
  final bool Function(ParagraphItem item, {required bool down})?
  onNavigateVertical;

  /// Invoked on horizontal arrow navigation at the start (`forward: false`) or
  /// end (`forward: true`) of this paragraph; returns `true` if handled.
  final bool Function(ParagraphItem item, {required bool forward})?
  onNavigateHorizontal;

  /// Invoked on document-boundary shortcuts (e.g., Ctrl+Home / Ctrl+End).
  final void Function({required bool toEnd})? onNavigateDocumentBoundary;

  /// Invoked on PageUp (`forward: false`) or PageDown (`forward: true`).
  final void Function(ParagraphItem item, {required bool forward})?
  onNavigatePage;

  /// Invoked on Shift+ArrowUp (`down: false`) or Shift+ArrowDown (`down: true`)
  /// to promote/extend selection across paragraphs when at line edges.
  final bool Function(ParagraphItem item, {required bool down})?
  onExtendSelectionVertical;

  /// Invoked on Shift+ArrowLeft (`forward: false`) or Shift+ArrowRight
  /// (`forward: true`) when the selection extent is at the paragraph boundary.
  final bool Function(ParagraphItem item, {required bool forward})?
  onExtendSelectionHorizontal;

  /// Invoked on Shift+Ctrl+Home (`toEnd: false`) or Shift+Ctrl+End
  /// (`toEnd: true`) to extend selection to the document boundary.
  final void Function(ParagraphItem item, {required bool toEnd})?
  onExtendSelectionToDocumentBoundary;

  /// Invoked on Shift+PageUp (`forward: false`) or Shift+PageDown
  /// (`forward: true`) to extend selection by one viewport page.
  final void Function(ParagraphItem item, {required bool forward})?
  onExtendSelectionPage;

  /// Invoked to reset any sticky horizontal caret column on non-vertical keys.
  final VoidCallback? onClearPreferredCaretX;

  /// Text style applied to paragraph content.
  final TextStyle? style;

  /// Placeholder text displayed when empty and [allowPlaceholder] is `true`.
  final String? hintText;

  /// Text style applied to [hintText].
  final TextStyle? hintStyle;

  /// Horizontal text alignment within this paragraph.
  final TextAlign textAlign;

  /// Caret color.
  final Color? cursorColor;

  /// Highlight color for cross-paragraph selection.
  final Color? selectionColor;

  /// Vertical spacing around paragraphs (split evenly above and below).
  final double paragraphSpacing;

  /// Whether editing is disabled while keeping selection available.
  final bool readOnly;

  /// Whether this field should request focus on mount.
  final bool autofocus;

  /// Whether text selection interactions are enabled.
  final bool enableInteractiveSelection;

  /// Whether non-collapsed native selections in this paragraph are promoted to
  /// cross-paragraph handles.
  final bool promoteSingleParagraphSelection;

  /// Whether this paragraph automatically detects RTL/LTR direction from its
  /// first strong directional character (Android native `FIRSTSTRONG_LTR`).
  final bool autoDetectDirection;

  /// Capitalization behavior for the soft keyboard.
  final TextCapitalization textCapitalization;

  /// Whether to enable autocorrect.
  final bool autocorrect;

  /// Whether to show keyboard suggestions.
  final bool enableSuggestions;

  /// Brightness of the on-screen keyboard on iOS.
  final Brightness? keyboardAppearance;

  /// Invoked when the logical text of this paragraph changes.
  final VoidCallback? onTextEdited;

  /// Invoked when the underlying [TextField] reports a non-collapsed native
  /// selection while cross-paragraph selection is inactive.
  final VoidCallback? onNativeSelectionChanged;

  @override
  State<ParagraphField> createState() => _ParagraphFieldState();
}

class _ParagraphFieldState extends State<ParagraphField>
    with AutomaticKeepAliveClientMixin {
  late ParagraphInputFormatter _inputFormatter;
  late List<TextInputFormatter> _formatters;
  ParagraphHighlightRange? _currentHighlight;
  TextDirection? _detectedDirection;
  bool _directionListenerAttached = false;
  FocusNode? _observedFocusNode;

  @override
  bool get wantKeepAlive =>
      !widget.item.isRemoved && (widget.item.focusNode?.hasFocus ?? false);

  @override
  void initState() {
    super.initState();
    widget.item.attach(
      context: context,
      onKeyEvent: _handleKeyEvent,
      onTextEdited: widget.onTextEdited,
      onNativeSelectionChanged: widget.onNativeSelectionChanged,
      isCrossSelectionActive: _isCrossSelectionActive,
      owner: this,
    );
    _syncFocusKeepAliveListener();
    _syncDirectionListener();
    widget.controller.registerMounted(widget.item);
    widget.controller.crossSelectionNotifier.addListener(
      _onCrossSelectionChanged,
    );
    _currentHighlight = widget.controller.highlightRangeForParagraph(
      widget.item.id,
      widget.item.text.length,
    );

    _inputFormatter = ParagraphInputFormatter(
      item: widget.item,
      onSplit: widget.onSplit,
      onBackspaceAtStart: widget.onBackspaceAtStart,
      deferEmptySentinelBackspace: isMobileWebPlatform,
    );
    _formatters = <TextInputFormatter>[_inputFormatter];
  }

  bool _isCrossSelectionActive() =>
      widget.controller.isCrossSelectionActive.value;

  void _syncFocusKeepAliveListener() {
    final nextNode = widget.item.focusNode;
    if (identical(_observedFocusNode, nextNode)) return;
    _observedFocusNode?.removeListener(_onFocusChangedForKeepAlive);
    _observedFocusNode = nextNode;
    _observedFocusNode?.addListener(_onFocusChangedForKeepAlive);
    updateKeepAlive();
  }

  void _onFocusChangedForKeepAlive() {
    if (!mounted) return;
    if (isMobileWebPlatform && (_observedFocusNode?.hasFocus ?? false)) {
      _inputFormatter.markFocusGained();
    }
    updateKeepAlive();
  }

  void _syncDirectionListener() {
    final textController = widget.item.controller;
    if (textController == null) return;
    if (widget.autoDetectDirection && !_directionListenerAttached) {
      textController.addListener(_onControllerTextChangedForDirection);
      _directionListenerAttached = true;
    } else if (!widget.autoDetectDirection && _directionListenerAttached) {
      textController.removeListener(_onControllerTextChangedForDirection);
      _directionListenerAttached = false;
      _detectedDirection = null;
    }
  }

  TextDirection _resolveAutoDirection() {
    final text = widget.item.text;
    if (text.isEmpty &&
        widget.allowPlaceholder &&
        widget.hintText != null &&
        widget.hintText!.isNotEmpty) {
      return detectParagraphDirection(
        widget.hintText!,
        fallback: TextDirection.ltr,
      );
    }
    return detectParagraphDirection(text, fallback: TextDirection.ltr);
  }

  void _onControllerTextChangedForDirection() {
    if (!mounted || !widget.autoDetectDirection || widget.item.isRemoved) {
      return;
    }
    final next = _resolveAutoDirection();
    if (next != _detectedDirection) {
      setState(() {
        _detectedDirection = next;
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.autoDetectDirection) {
      _detectedDirection = _resolveAutoDirection();
    }
  }

  @override
  void didUpdateWidget(covariant ParagraphField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final itemChanged = !identical(oldWidget.item, widget.item);
    final controllerChanged = oldWidget.controller != widget.controller;

    if (itemChanged) {
      _observedFocusNode?.removeListener(_onFocusChangedForKeepAlive);
      _observedFocusNode = null;
      if (_directionListenerAttached) {
        oldWidget.item.controller?.removeListener(
          _onControllerTextChangedForDirection,
        );
        _directionListenerAttached = false;
      }
      oldWidget.item.detach(owner: this);
      if (!oldWidget.item.isAttached) {
        oldWidget.controller.unregisterMounted(oldWidget.item);
      }
    }

    if (controllerChanged) {
      if (!itemChanged) {
        oldWidget.controller.unregisterMounted(oldWidget.item);
      }
      oldWidget.controller.crossSelectionNotifier.removeListener(
        _onCrossSelectionChanged,
      );
      widget.controller.crossSelectionNotifier.addListener(
        _onCrossSelectionChanged,
      );
    }

    if (itemChanged) {
      _inputFormatter.dispose();
      widget.item.attach(
        context: context,
        onKeyEvent: _handleKeyEvent,
        onTextEdited: widget.onTextEdited,
        onNativeSelectionChanged: widget.onNativeSelectionChanged,
        isCrossSelectionActive: _isCrossSelectionActive,
        owner: this,
      );
      widget.controller.registerMounted(widget.item);
      _inputFormatter = ParagraphInputFormatter(
        item: widget.item,
        onSplit: widget.onSplit,
        onBackspaceAtStart: widget.onBackspaceAtStart,
        deferEmptySentinelBackspace: isMobileWebPlatform,
      );
      _formatters = <TextInputFormatter>[_inputFormatter];
      _currentHighlight = widget.controller.highlightRangeForParagraph(
        widget.item.id,
        widget.item.text.length,
      );
      _syncDirectionListener();
      if (widget.autoDetectDirection) {
        _detectedDirection = _resolveAutoDirection();
      }
    } else {
      if (controllerChanged) {
        widget.controller.registerMounted(widget.item);
        _currentHighlight = widget.controller.highlightRangeForParagraph(
          widget.item.id,
          widget.item.text.length,
        );
      }
      widget.item.updateContext(
        context,
        onTextEdited: widget.onTextEdited,
        onNativeSelectionChanged: widget.onNativeSelectionChanged,
        isCrossSelectionActive: _isCrossSelectionActive,
        owner: this,
      );
    }

    _syncFocusKeepAliveListener();
    if (!itemChanged &&
        (oldWidget.autoDetectDirection != widget.autoDetectDirection ||
            oldWidget.allowPlaceholder != widget.allowPlaceholder ||
            oldWidget.hintText != widget.hintText)) {
      _syncDirectionListener();
      if (widget.autoDetectDirection) {
        _detectedDirection = _resolveAutoDirection();
      }
    }
    _inputFormatter.onSplit = widget.onSplit;
    _inputFormatter.onBackspaceAtStart = widget.onBackspaceAtStart;
    _inputFormatter.deferEmptySentinelBackspace = isMobileWebPlatform;
  }

  @override
  void deactivate() {
    widget.item.clearContext(owner: this);
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    widget.item.updateContext(
      context,
      onTextEdited: widget.onTextEdited,
      onNativeSelectionChanged: widget.onNativeSelectionChanged,
      isCrossSelectionActive: _isCrossSelectionActive,
      owner: this,
    );
  }

  @override
  void dispose() {
    _inputFormatter.dispose();
    _observedFocusNode?.removeListener(_onFocusChangedForKeepAlive);
    _observedFocusNode = null;
    if (_directionListenerAttached) {
      widget.item.controller?.removeListener(
        _onControllerTextChangedForDirection,
      );
      _directionListenerAttached = false;
    }
    widget.controller.crossSelectionNotifier.removeListener(
      _onCrossSelectionChanged,
    );
    widget.item.detach(owner: this);
    if (!widget.item.isAttached) {
      widget.controller.unregisterMounted(widget.item);
    }
    super.dispose();
  }

  void _onCrossSelectionChanged() {
    if (!mounted) return;
    final next = widget.controller.highlightRangeForParagraph(
      widget.item.id,
      widget.item.text.length,
    );
    if (next != _currentHighlight) {
      setState(() {
        _currentHighlight = next;
      });
    }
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

  static bool _isPrimaryShortcutPressed(HardwareKeyboard hw) {
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      return hw.isMetaPressed && !hw.isControlPressed && !hw.isAltPressed;
    }
    return hw.isControlPressed && !hw.isMetaPressed && !hw.isAltPressed;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final item = widget.item;
    if (item.isRemoved || !mounted) return KeyEventResult.ignored;

    // While cross-paragraph selection is active, let all key events bubble up
    // to LargeTextEditor's selection FocusNode without dropping rapid repeats.
    if (widget.controller.crossSelection != null) {
      return KeyEventResult.ignored;
    }

    if (event is KeyDownEvent || event is KeyRepeatEvent) {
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
        widget.onClearPreferredCaretX?.call();
      }

      final composing = item.controller?.value.composing;
      final isComposing =
          composing != null && composing.isValid && !composing.isCollapsed;

      // On mobile browsers, soft-keyboard Enter on an empty sentinel `<textarea>`
      // can cause the browser IME to clear `\u200B` to `""` before inserting a
      // newline, which would otherwise look like a sentinel backspace. Split
      // directly on Enter and suppress any trailing DOM input echo.
      if (isMobileWebPlatform &&
          !widget.readOnly &&
          !isComposing &&
          !hasAnyShortcutModifier &&
          !hasAlt &&
          (key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter)) {
        final logicalText = item.text;
        final logicalSel = item.selection;
        final start = logicalSel.isValid
            ? logicalSel.start.clamp(0, logicalText.length)
            : logicalText.length;
        final end = logicalSel.isValid
            ? logicalSel.end.clamp(0, logicalText.length)
            : logicalText.length;
        final prefix = logicalText.substring(0, start);
        final suffix = logicalText.substring(end);
        _inputFormatter.markEnterKeyHandled();
        widget.controller.splitParagraph(item, <String>[prefix, suffix], 1, 0);
        return KeyEventResult.handled;
      }

      // Backspace at start of paragraph -> merge with previous paragraph.
      if (!widget.readOnly &&
          !isComposing &&
          key == LogicalKeyboardKey.backspace) {
        final controller = item.controller;
        if (controller == null) return KeyEventResult.ignored;
        final sel = controller.selection;
        final logicalStartThreshold = item.hasSentinel ? 1 : 0;
        if (sel.isValid &&
            sel.isCollapsed &&
            sel.start <= logicalStartThreshold) {
          if (item.hasSentinel) {
            _inputFormatter.cancelPendingBackspace();
            widget.onBackspaceAtStart();
            return KeyEventResult.handled;
          }
        }
      }

      // Forward Delete at end of paragraph -> merge next paragraph into this one.
      if (!widget.readOnly &&
          !hasShift &&
          !hw.isMetaPressed &&
          !hasAlt &&
          key == LogicalKeyboardKey.delete) {
        final controller = item.controller;
        if (controller == null) return KeyEventResult.ignored;
        final sel = controller.selection;
        if (sel.isValid && sel.isCollapsed) {
          final logicalOffset = item.selection.baseOffset;
          if (logicalOffset >= item.text.length &&
              widget.onDeleteAtEnd != null) {
            final idx = widget.controller.indexOfId(item.id);
            if (idx != null && idx < widget.controller.paragraphCount - 1) {
              widget.onDeleteAtEnd!();
              return KeyEventResult.handled;
            }
          }
        }
      }

      // Ctrl+A / Cmd+A -> select all across all paragraphs.
      if (widget.enableInteractiveSelection &&
          hasPrimaryShortcut &&
          !hasShift &&
          key == LogicalKeyboardKey.keyA &&
          (widget.controller.paragraphCount > 1 ||
              widget.item.text.isNotEmpty)) {
        widget.controller.selectAll();
        return KeyEventResult.handled;
      }

      // Ctrl+Home / Ctrl+End (and Cmd+ArrowUp / Cmd+ArrowDown on macOS) ->
      // jump or extend selection to start / end of document.
      if (!hasAlt) {
        final isDocStart =
            (hasPrimaryShortcut && key == LogicalKeyboardKey.home) ||
            (defaultTargetPlatform == TargetPlatform.macOS &&
                hasPrimaryShortcut &&
                key == LogicalKeyboardKey.arrowUp);
        if (isDocStart) {
          if (hasShift) {
            if (widget.enableInteractiveSelection &&
                widget.onExtendSelectionToDocumentBoundary != null) {
              widget.onExtendSelectionToDocumentBoundary!(item, toEnd: false);
              return KeyEventResult.handled;
            }
          } else if (widget.onNavigateDocumentBoundary != null) {
            widget.onNavigateDocumentBoundary!(toEnd: false);
            return KeyEventResult.handled;
          }
        }

        final isDocEnd =
            (hasPrimaryShortcut && key == LogicalKeyboardKey.end) ||
            (defaultTargetPlatform == TargetPlatform.macOS &&
                hasPrimaryShortcut &&
                key == LogicalKeyboardKey.arrowDown);
        if (isDocEnd) {
          if (hasShift) {
            if (widget.enableInteractiveSelection &&
                widget.onExtendSelectionToDocumentBoundary != null) {
              widget.onExtendSelectionToDocumentBoundary!(item, toEnd: true);
              return KeyEventResult.handled;
            }
          } else if (widget.onNavigateDocumentBoundary != null) {
            widget.onNavigateDocumentBoundary!(toEnd: true);
            return KeyEventResult.handled;
          }
        }
      }

      // PageUp / PageDown (with or without Shift) -> scroll by viewport page.
      if (!hasAnyShortcutModifier &&
          !hasAlt &&
          (key == LogicalKeyboardKey.pageUp ||
              key == LogicalKeyboardKey.pageDown)) {
        final forward = key == LogicalKeyboardKey.pageDown;
        if (hasShift) {
          if (widget.enableInteractiveSelection &&
              widget.onExtendSelectionPage != null) {
            widget.onExtendSelectionPage!(item, forward: forward);
            return KeyEventResult.handled;
          }
        } else if (widget.onNavigatePage != null) {
          widget.onNavigatePage!(item, forward: forward);
          return KeyEventResult.handled;
        }
      }

      // ArrowUp / ArrowDown (with or without Shift) -> cross paragraph boundary
      // when the caret/extent is on the first/last visual line.
      if (!hasAnyShortcutModifier &&
          !hasAlt &&
          (key == LogicalKeyboardKey.arrowUp ||
              key == LogicalKeyboardKey.arrowDown)) {
        final sel = item.controller?.selection;
        final down = key == LogicalKeyboardKey.arrowDown;
        if (hasShift) {
          if (widget.enableInteractiveSelection &&
              sel != null &&
              sel.isValid &&
              widget.onExtendSelectionVertical != null) {
            final handled = widget.onExtendSelectionVertical!(item, down: down);
            if (handled) {
              return KeyEventResult.handled;
            }
          }
        } else if (sel != null &&
            sel.isValid &&
            sel.isCollapsed &&
            widget.onNavigateVertical != null) {
          final handled = widget.onNavigateVertical!(item, down: down);
          if (handled) {
            return KeyEventResult.handled;
          }
        }
      }

      // ArrowLeft / ArrowRight (with or without Shift) -> cross to
      // previous/next paragraph at start/end.
      // Flutter's DefaultTextEditingShortcuts maps ArrowRight to logical
      // forward (+1) and ArrowLeft to logical backward (-1) in both LTR and
      // RTL, so boundary crossing must match that same logical direction to
      // avoid trapping the caret at the paragraph edge.
      final allowAltHorizontal = defaultTargetPlatform == TargetPlatform.macOS;
      if (!hw.isMetaPressed &&
          (!hasAlt || allowAltHorizontal) &&
          (key == LogicalKeyboardKey.arrowLeft ||
              key == LogicalKeyboardKey.arrowRight)) {
        final sel = item.controller?.selection;
        final forward = key == LogicalKeyboardKey.arrowRight;
        if (hasShift) {
          if (widget.enableInteractiveSelection &&
              sel != null &&
              sel.isValid &&
              widget.onExtendSelectionHorizontal != null) {
            final logicalExtent = item.selection.extentOffset;
            final atBoundary = forward
                ? logicalExtent >= item.text.length
                : logicalExtent <= 0;
            if (atBoundary) {
              final handled = widget.onExtendSelectionHorizontal!(
                item,
                forward: forward,
              );
              if (handled) {
                return KeyEventResult.handled;
              }
            }
          }
        } else if (sel != null &&
            sel.isValid &&
            sel.isCollapsed &&
            widget.onNavigateHorizontal != null) {
          final logicalOffset = item.selection.baseOffset;
          final atBoundary = forward
              ? logicalOffset >= item.text.length
              : logicalOffset <= 0;
          if (atBoundary) {
            final handled = widget.onNavigateHorizontal!(
              item,
              forward: forward,
            );
            if (handled) {
              return KeyEventResult.handled;
            }
          }
        }
      }
    }
    return KeyEventResult.ignored;
  }

  Widget _buildContextMenu(
    BuildContext context,
    EditableTextState editableTextState,
  ) {
    if (isMobileWebPlatform &&
        widget.promoteSingleParagraphSelection &&
        !editableTextState.textEditingValue.selection.isCollapsed) {
      return const SizedBox.shrink();
    }
    var hasSelectAll = false;
    final items = editableTextState.contextMenuButtonItems.map((buttonItem) {
      if (buttonItem.type == ContextMenuButtonType.selectAll &&
          (widget.controller.paragraphCount > 1 ||
              widget.item.text.isNotEmpty)) {
        hasSelectAll = true;
        return ContextMenuButtonItem(
          type: ContextMenuButtonType.selectAll,
          label: buttonItem.label,
          onPressed: () {
            editableTextState.hideToolbar();
            widget.controller.selectAll();
          },
        );
      }
      if (!widget.readOnly && buttonItem.type == ContextMenuButtonType.paste) {
        return ContextMenuButtonItem(
          type: ContextMenuButtonType.paste,
          label: buttonItem.label,
          onPressed: () {
            editableTextState.hideToolbar();
            unawaited(() async {
              ClipboardData? data;
              try {
                data = await Clipboard.getData(Clipboard.kTextPlain);
              } on Object {
                return;
              }
              final text = data?.text;
              if (mounted &&
                  !widget.readOnly &&
                  text != null &&
                  text.isNotEmpty) {
                widget.controller.pasteIntoParagraph(widget.item, text);
              }
            }());
          },
        );
      }
      return buttonItem;
    }).toList();

    if (!hasSelectAll &&
        widget.enableInteractiveSelection &&
        widget.controller.paragraphCount > 1) {
      items.add(
        ContextMenuButtonItem(
          type: ContextMenuButtonType.selectAll,
          onPressed: () {
            editableTextState.hideToolbar();
            widget.controller.selectAll();
          },
        ),
      );
    }

    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editableTextState.contextMenuAnchors,
      buttonItems: items,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final item = widget.item;
    item.updateContext(
      context,
      onTextEdited: widget.onTextEdited,
      onNativeSelectionChanged: widget.onNativeSelectionChanged,
      isCrossSelectionActive: _isCrossSelectionActive,
      owner: this,
    );

    final highlight = _currentHighlight;
    final ambientDirection = Directionality.of(context);
    final effectiveDirection = widget.autoDetectDirection
        ? (_detectedDirection ?? _resolveAutoDirection())
        : ambientDirection;
    if (widget.autoDetectDirection) {
      _detectedDirection = effectiveDirection;
    }
    final verticalHalfSpacing = widget.paragraphSpacing / 2;

    Widget content = Stack(
      children: [
        if (highlight != null)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: ParagraphSelectionPainter(
                  item: item,
                  range: highlight,
                  textDirection: effectiveDirection,
                  color: resolveSelectionColor(context, widget.selectionColor),
                  textStyle: widget.style,
                  textAlign: widget.textAlign,
                ),
              ),
            ),
          ),
        ValueListenableBuilder<bool>(
          valueListenable: widget.controller.isCrossSelectionActive,
          builder: (context, crossActive, _) {
            final baseSelectionTheme = TextSelectionTheme.of(context);
            return IgnorePointer(
              ignoring: crossActive,
              child: TextSelectionTheme(
                data: crossActive
                    ? baseSelectionTheme.copyWith(
                        selectionColor: Colors.transparent,
                        selectionHandleColor: Colors.transparent,
                      )
                    : baseSelectionTheme,
                child: TextField(
                  controller: item.controller,
                  focusNode: item.focusNode,
                  autofocus: widget.autofocus,
                  readOnly: widget.readOnly || crossActive,
                  showCursor: !widget.readOnly && !crossActive,
                  enableInteractiveSelection:
                      widget.enableInteractiveSelection && !crossActive,
                  selectionWidthStyle: ui.BoxWidthStyle.tight,
                  selectionHeightStyle:
                      ui.BoxHeightStyle.includeLineSpacingMiddle,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textAlign: widget.textAlign,
                  textDirection: effectiveDirection,
                  textCapitalization: widget.textCapitalization,
                  autocorrect: widget.autocorrect,
                  enableSuggestions: widget.enableSuggestions,
                  keyboardAppearance: widget.keyboardAppearance,
                  maxLines: null,
                  minLines: 1,
                  style: widget.style,
                  cursorColor: widget.cursorColor,
                  inputFormatters: widget.readOnly ? const [] : _formatters,
                  contextMenuBuilder: _buildContextMenu,
                  decoration: InputDecoration.collapsed(
                    hintText: widget.allowPlaceholder ? widget.hintText : null,
                    hintStyle: widget.hintStyle,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );

    if (widget.autoDetectDirection) {
      content = Directionality(
        textDirection: effectiveDirection,
        child: content,
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(vertical: verticalHalfSpacing),
      child: content,
    );
  }
}
