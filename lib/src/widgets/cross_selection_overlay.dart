/// @docImport 'large_text_editor.dart';
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/large_text_editor_controller.dart';
import '../models/toolbar_labels.dart';
import '../utils/bidi_utils.dart';
import '../utils/selection_geometry.dart';
import 'selection_painters.dart';

/// Builder for a custom floating cross-paragraph selection toolbar.
typedef LargeTextSelectionToolbarBuilder = Widget Function(
  BuildContext context,
  LargeTextEditorController controller,
);

/// Widget keys exposed by [LargeTextEditor] for tests and integration scripts.
abstract final class LargeTextEditorKeys {
  /// Key for the tappable empty space below the last paragraph.
  static const ValueKey<String> bottomTapArea = ValueKey<String>(
    'bottom_tap_area',
  );

  /// Key for the center sliver inside the editor's [CustomScrollView].
  static const ValueKey<String> centerSliver = ValueKey<String>(
    'center_sliver',
  );

  /// Key for the start teardrop selection handle.
  static const ValueKey<String> startHandle = ValueKey<String>(
    'selection_start_handle',
  );

  /// Key for the end teardrop selection handle.
  static const ValueKey<String> endHandle = ValueKey<String>(
    'selection_end_handle',
  );

  /// Key for the floating cross-paragraph selection toolbar.
  static const ValueKey<String> selectionToolbar = ValueKey<String>(
    'selection_toolbar',
  );
}

/// Overlay that paints draggable selection handles and the floating toolbar
/// while a cross-paragraph selection is active.
class CrossSelectionOverlay extends StatefulWidget {
  /// Creates a cross-selection overlay.
  const CrossSelectionOverlay({
    super.key,
    required this.stackKey,
    required this.controller,
    required this.scrollController,
    required this.labels,
    required this.readOnly,
    required this.onHandleDragStart,
    required this.onHandleDragUpdate,
    required this.onHandleDragEnd,
    this.autoDetectDirection = false,
    this.isDraggingSelection,
    this.selectionHandleColor,
    this.toolbarDisplayMode = LargeTextToolbarDisplayMode.text,
    this.toolbarBackgroundColor,
    this.toolbarTextStyle,
    this.toolbarBuilder,
    this.onShare,
  });

  /// Key of the enclosing editor [Stack], used for coordinate conversion.
  final GlobalKey stackKey;

  /// Controller owning the active document and cross-paragraph selection.
  final LargeTextEditorController controller;

  /// Scroll controller observed to reposition handles and toolbar on scroll.
  final ScrollController scrollController;

  /// Optional notifier set to `true` while an initial pointer drag is active.
  final ValueListenable<bool>? isDraggingSelection;

  /// Labels used for toolbar buttons, tooltips, and semantics.
  final LargeTextEditorLabels labels;

  /// Whether editing actions (cut, paste, delete) are hidden.
  final bool readOnly;

  /// Whether handle orientation follows per-paragraph BiDi detection.
  final bool autoDetectDirection;

  /// Optional override for the teardrop handle color.
  final Color? selectionHandleColor;

  /// Display mode for buttons in the default toolbar.
  final LargeTextToolbarDisplayMode toolbarDisplayMode;

  /// Optional background color for the default toolbar.
  final Color? toolbarBackgroundColor;

  /// Optional text and icon style for buttons in the default toolbar.
  final TextStyle? toolbarTextStyle;

  /// Custom builder replacing the default floating toolbar.
  final LargeTextSelectionToolbarBuilder? toolbarBuilder;

  /// Optional callback invoked when the Share button is tapped.
  final ValueChanged<String>? onShare;

  /// Called when the user begins dragging either selection handle.
  final void Function({required bool isStartHandle}) onHandleDragStart;

  /// Called with the pointer's global position during a handle drag.
  final ValueChanged<Offset> onHandleDragUpdate;

  /// Called when a handle drag completes or is cancelled.
  final VoidCallback onHandleDragEnd;

  @override
  State<CrossSelectionOverlay> createState() => _CrossSelectionOverlayState();
}

class _CrossSelectionOverlayState extends State<CrossSelectionOverlay> {
  final GlobalKey _toolbarMeasureKey = GlobalKey();
  bool _rebuildScheduled = false;
  bool _measureScheduled = false;
  bool? _draggingStartHandle;
  int? _activeHandlePointerId;
  double _measuredToolbarHeight = 46.0;
  Widget? _cachedToolbarWidget;

  @override
  void initState() {
    super.initState();
    widget.controller.crossSelectionNotifier.addListener(_onSelectionChanged);
    widget.scrollController.addListener(_onScroll);
    widget.isDraggingSelection?.addListener(_onDraggingSelectionChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cachedToolbarWidget = null;
  }

  @override
  void didUpdateWidget(covariant CrossSelectionOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    _cachedToolbarWidget = null;
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.crossSelectionNotifier.removeListener(
        _onSelectionChanged,
      );
      widget.controller.crossSelectionNotifier.addListener(_onSelectionChanged);
    }
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_onScroll);
      widget.scrollController.addListener(_onScroll);
    }
    if (oldWidget.isDraggingSelection != widget.isDraggingSelection) {
      oldWidget.isDraggingSelection?.removeListener(
        _onDraggingSelectionChanged,
      );
      widget.isDraggingSelection?.addListener(_onDraggingSelectionChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.crossSelectionNotifier.removeListener(
      _onSelectionChanged,
    );
    widget.scrollController.removeListener(_onScroll);
    widget.isDraggingSelection?.removeListener(_onDraggingSelectionChanged);
    if (_draggingStartHandle != null) {
      _draggingStartHandle = null;
      _activeHandlePointerId = null;
      widget.onHandleDragEnd();
    }
    super.dispose();
  }

  void _onDraggingSelectionChanged() {
    if (mounted) setState(() {});
  }

  void _onSelectionChanged() {
    _cachedToolbarWidget = null;
    _scheduleRebuild();
  }

  void _onScroll() {
    if (widget.controller.crossSelection == null) return;
    _scheduleRebuild();
  }

  void _scheduleRebuild() {
    if (_rebuildScheduled) return;
    _rebuildScheduled = true;
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rebuildScheduled = false;
      if (mounted) setState(() {});
    });
  }

  void _scheduleToolbarMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final box =
          _toolbarMeasureKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final nextHeight = box.size.height;
      if (nextHeight > 0 && (nextHeight - _measuredToolbarHeight).abs() > 0.5) {
        setState(() {
          _measuredToolbarHeight = nextHeight;
        });
      }
    });
  }

  void _handleDragStart({required bool isStartHandle}) {
    if (_draggingStartHandle != null && _draggingStartHandle != isStartHandle) {
      return;
    }
    if (_draggingStartHandle != isStartHandle && mounted) {
      setState(() {
        _draggingStartHandle = isStartHandle;
      });
    } else {
      _draggingStartHandle = isStartHandle;
    }
    widget.onHandleDragStart(isStartHandle: isStartHandle);
  }

  void _handleDragUpdate(Offset globalPosition, {required bool isStartHandle}) {
    if (_draggingStartHandle != isStartHandle) return;
    widget.onHandleDragUpdate(globalPosition);
  }

  void _handleDragEnd({required bool isStartHandle}) {
    if (_draggingStartHandle != isStartHandle) return;
    _activeHandlePointerId = null;
    if (mounted) {
      setState(() {
        _draggingStartHandle = null;
      });
    } else {
      _draggingStartHandle = null;
    }
    widget.onHandleDragEnd();
  }

  void _onHandlePointerDown(
    PointerDownEvent event, {
    required bool isStartHandle,
  }) {
    if (_draggingStartHandle != null && _draggingStartHandle != isStartHandle) {
      return;
    }
    _activeHandlePointerId ??= event.pointer;
  }

  void _onHandlePointerUpOrCancel(
    PointerEvent event, {
    required bool isStartHandle,
  }) {
    if (_activeHandlePointerId != null &&
        event.pointer != _activeHandlePointerId) {
      return;
    }
    _handleDragEnd(isStartHandle: isStartHandle);
  }

  Widget _buildToolbar(BuildContext context) {
    if (widget.toolbarBuilder != null) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        child: KeyedSubtree(
          key: LargeTextEditorKeys.selectionToolbar,
          child: widget.toolbarBuilder!(context, widget.controller),
        ),
      );
    }

    final theme = Theme.of(context);
    final toolbarBg =
        widget.toolbarBackgroundColor ?? theme.colorScheme.surface;
    final buttonTextStyle =
        widget.toolbarTextStyle ??
        TextStyle(
          color: theme.colorScheme.onSurface,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        );

    return Material(
      key: LargeTextEditorKeys.selectionToolbar,
      elevation: 6,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      color: toolbarBg,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!widget.readOnly)
              _ToolbarButton(
                label: widget.labels.cut,
                icon: Icons.content_cut,
                displayMode: widget.toolbarDisplayMode,
                style: buttonTextStyle,
                onTap: () => unawaited(widget.controller.cutCrossSelection()),
              ),
            _ToolbarButton(
              label: widget.labels.copy,
              icon: Icons.copy,
              displayMode: widget.toolbarDisplayMode,
              style: buttonTextStyle,
              onTap: () => unawaited(widget.controller.copyCrossSelection()),
            ),
            if (!widget.readOnly)
              _ToolbarButton(
                label: widget.labels.paste,
                icon: Icons.content_paste,
                displayMode: widget.toolbarDisplayMode,
                style: buttonTextStyle,
                onTap: () => unawaited(widget.controller.pasteCrossSelection()),
              ),
            _ToolbarButton(
              label: widget.labels.selectAll,
              icon: Icons.select_all,
              displayMode: widget.toolbarDisplayMode,
              style: buttonTextStyle,
              onTap: widget.controller.selectAll,
            ),
            if (widget.onShare != null)
              _ToolbarButton(
                label: widget.labels.share,
                icon: Icons.share,
                displayMode: widget.toolbarDisplayMode,
                style: buttonTextStyle,
                onTap: () {
                  final selected = widget.controller.getSelectedText();
                  if (selected.isEmpty) return;
                  final norm = widget.controller.getNormalizedCrossSelection();
                  widget.controller.clearCrossSelection();
                  if (norm != null) {
                    widget.controller.focusParagraphAt(
                      norm.end.paragraphId,
                      norm.endIndex,
                      norm.end.offset,
                    );
                  }
                  widget.onShare!(selected);
                },
              ),
            if (!widget.readOnly)
              _ToolbarButton(
                label: widget.labels.delete,
                icon: Icons.delete_outline,
                displayMode: widget.toolbarDisplayMode,
                style: buttonTextStyle,
                onTap: widget.controller.deleteCrossSelection,
              ),
          ],
        ),
      ),
    );
  }

  Offset? _globalToLocal(Offset? global) {
    if (global == null) return null;
    final box =
        widget.stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.globalToLocal(global);
  }

  @override
  Widget build(BuildContext context) {
    final norm = widget.controller.getNormalizedCrossSelection();
    if (norm == null) {
      _draggingStartHandle = null;
      _activeHandlePointerId = null;
      _cachedToolbarWidget = null;
      return const SizedBox.shrink();
    }

    if (widget.isDraggingSelection?.value ?? false) {
      return const SizedBox.shrink();
    }

    final stackBox =
        widget.stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (stackBox == null || !stackBox.hasSize) {
      _scheduleRebuild();
      return const SizedBox.shrink();
    }

    final stackSize = stackBox.size;
    final ambientDirection = Directionality.of(context);
    final startItem = widget.controller.itemById(norm.start.paragraphId);
    final endItem = widget.controller.itemById(norm.end.paragraphId);

    final startDirection = widget.autoDetectDirection && startItem != null
        ? detectParagraphDirection(startItem.text, fallback: TextDirection.ltr)
        : ambientDirection;
    final endDirection = widget.autoDetectDirection && endItem != null
        ? detectParagraphDirection(endItem.text, fallback: TextDirection.ltr)
        : ambientDirection;

    final startLocal = _globalToLocal(
      startItem?.globalCaretBottomForLogicalOffset(norm.start.offset),
    );
    final endLocal = _globalToLocal(
      endItem?.globalCaretBottomForLogicalOffset(norm.end.offset),
    );

    final showStartHandle =
        startLocal != null &&
        startLocal.dy >= -8 &&
        startLocal.dy <= stackSize.height + 24;
    final showEndHandle =
        endLocal != null &&
        endLocal.dy >= -8 &&
        endLocal.dy <= stackSize.height + 24;

    const handleHitSize = 48.0;
    const innerTipOffset = 13.0;
    const handleTipY = 6.0;
    final toolbarHeight = _measuredToolbarHeight;

    final startLeansRight = startDirection == TextDirection.rtl;
    final startTipX = startLeansRight
        ? innerTipOffset
        : handleHitSize - innerTipOffset;
    final endLeansRight = endDirection != TextDirection.rtl;
    final endTipX = endLeansRight
        ? innerTipOffset
        : handleHitSize - innerTipOffset;

    final startLineHeight =
        startItem?.findRenderEditable()?.preferredLineHeight ?? 28.0;
    final endLineHeight =
        endItem?.findRenderEditable()?.preferredLineHeight ?? 28.0;

    final topmostTextY = showStartHandle
        ? startLocal.dy - startLineHeight
        : (showEndHandle ? endLocal.dy - endLineHeight : 24.0);
    final bottommostHandleY = showEndHandle
        ? endLocal.dy + 42
        : (showStartHandle ? startLocal.dy + 42 : 68.0);

    final maxToolbarTop = (stackSize.height - toolbarHeight - 8).clamp(
      8.0,
      double.infinity,
    );
    final double toolbarTop;
    if (topmostTextY - toolbarHeight - 10 >= 8) {
      toolbarTop = (topmostTextY - toolbarHeight - 10).clamp(
        8.0,
        maxToolbarTop,
      );
    } else if (bottommostHandleY + 6 + toolbarHeight <= stackSize.height - 8) {
      toolbarTop = bottommostHandleY + 6;
    } else {
      toolbarTop = maxToolbarTop;
    }

    final keepStartMounted = showStartHandle || _draggingStartHandle == true;
    final keepEndMounted = showEndHandle || _draggingStartHandle == false;
    final handleColor = resolveSelectionHandleColor(
      context,
      widget.selectionHandleColor,
    );

    final showToolbar = _draggingStartHandle == null;
    final Widget? toolbarWidget;
    if (showToolbar) {
      toolbarWidget = _cachedToolbarWidget ??= _buildToolbar(context);
      _scheduleToolbarMeasure();
    } else {
      toolbarWidget = null;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (toolbarWidget != null)
          Positioned(
            key: const ValueKey<String>('selection_toolbar_position'),
            left: 8,
            right: 8,
            top: toolbarTop,
            child: Align(
              alignment: Alignment.center,
              child: KeyedSubtree(
                key: _toolbarMeasureKey,
                child: toolbarWidget,
              ),
            ),
          ),
        if (keepStartMounted)
          Positioned(
            key: const ValueKey<String>('selection_start_handle_position'),
            left: showStartHandle ? startLocal.dx - startTipX : -200,
            top: showStartHandle ? startLocal.dy - handleTipY : -200,
            width: handleHitSize,
            height: handleHitSize,
            child: Listener(
              onPointerDown: (e) =>
                  _onHandlePointerDown(e, isStartHandle: true),
              onPointerUp: (e) =>
                  _onHandlePointerUpOrCancel(e, isStartHandle: true),
              onPointerCancel: (e) =>
                  _onHandlePointerUpOrCancel(e, isStartHandle: true),
              child: GestureDetector(
                key: LargeTextEditorKeys.startHandle,
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onPanDown: (_) => _handleDragStart(isStartHandle: true),
                onPanStart: (details) => _handleDragUpdate(
                  details.globalPosition,
                  isStartHandle: true,
                ),
                onPanUpdate: (details) => _handleDragUpdate(
                  details.globalPosition,
                  isStartHandle: true,
                ),
                onPanEnd: (_) => _handleDragEnd(isStartHandle: true),
                onPanCancel: () => _handleDragEnd(isStartHandle: true),
                child: CustomPaint(
                  painter: SelectionHandlePainter(
                    leanRight: startLeansRight,
                    tipX: startTipX,
                    color: handleColor,
                  ),
                ),
              ),
            ),
          ),
        if (keepEndMounted)
          Positioned(
            key: const ValueKey<String>('selection_end_handle_position'),
            left: showEndHandle ? endLocal.dx - endTipX : -200,
            top: showEndHandle ? endLocal.dy - handleTipY : -200,
            width: handleHitSize,
            height: handleHitSize,
            child: Listener(
              onPointerDown: (e) =>
                  _onHandlePointerDown(e, isStartHandle: false),
              onPointerUp: (e) =>
                  _onHandlePointerUpOrCancel(e, isStartHandle: false),
              onPointerCancel: (e) =>
                  _onHandlePointerUpOrCancel(e, isStartHandle: false),
              child: GestureDetector(
                key: LargeTextEditorKeys.endHandle,
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onPanDown: (_) => _handleDragStart(isStartHandle: false),
                onPanStart: (details) => _handleDragUpdate(
                  details.globalPosition,
                  isStartHandle: false,
                ),
                onPanUpdate: (details) => _handleDragUpdate(
                  details.globalPosition,
                  isStartHandle: false,
                ),
                onPanEnd: (_) => _handleDragEnd(isStartHandle: false),
                onPanCancel: () => _handleDragEnd(isStartHandle: false),
                child: CustomPaint(
                  painter: SelectionHandlePainter(
                    leanRight: endLeansRight,
                    tipX: endTipX,
                    color: handleColor,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.label,
    required this.icon,
    required this.displayMode,
    required this.style,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final LargeTextToolbarDisplayMode displayMode;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final iconSize = (style.fontSize ?? 13.0) + 5.0;
    final Widget content = switch (displayMode) {
      LargeTextToolbarDisplayMode.text => Text(label, style: style),
      LargeTextToolbarDisplayMode.icons => Icon(
        icon,
        size: iconSize,
        color: style.color,
      ),
      LargeTextToolbarDisplayMode.iconsAndText => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize, color: style.color),
          const SizedBox(width: 6),
          Text(label, style: style),
        ],
      ),
    };

    Widget button = InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: content,
      ),
    );

    if (displayMode == LargeTextToolbarDisplayMode.icons) {
      button = Tooltip(message: label, child: button);
    }

    return Semantics(button: true, label: label, child: button);
  }
}
