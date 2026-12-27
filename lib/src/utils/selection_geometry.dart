import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Resolves the active text selection highlight color from [override] or the
/// ambient theme.
Color resolveSelectionColor(BuildContext context, [Color? override]) {
  if (override != null) return override;
  final theme = Theme.of(context);
  return TextSelectionTheme.of(context).selectionColor ??
      DefaultSelectionStyle.of(context).selectionColor ??
      theme.colorScheme.primary.withValues(alpha: 0.40);
}

/// Resolves the active selection handle color from [override] or the ambient
/// theme.
Color resolveSelectionHandleColor(BuildContext context, [Color? override]) {
  if (override != null) return override;
  return TextSelectionTheme.of(context).selectionHandleColor ??
      Theme.of(context).colorScheme.primary;
}

/// Searches the render tree rooted at [object] for the first [RenderEditable].
RenderEditable? searchRenderEditable(RenderObject object) {
  if (object is RenderEditable) return object;
  RenderEditable? found;
  object.visitChildren((child) {
    found ??= searchRenderEditable(child);
  });
  return found;
}

/// Scrolls the enclosing [Scrollable] only when [context] extends outside the
/// visible viewport.
void ensureContextVisible(BuildContext context) {
  final renderObject = context.findRenderObject();
  if (renderObject is! RenderBox || !renderObject.hasSize) return;
  final scrollableState = Scrollable.maybeOf(context);
  if (scrollableState == null) return;

  final viewport = scrollableState.context.findRenderObject();
  if (viewport is! RenderBox || !viewport.hasSize) return;

  final rect = renderObject.paintBounds;
  final topLeft = MatrixUtils.transformPoint(
    renderObject.getTransformTo(viewport),
    rect.topLeft,
  );
  final bottomRight = MatrixUtils.transformPoint(
    renderObject.getTransformTo(viewport),
    rect.bottomRight,
  );

  if (topLeft.dy < 0) {
    Scrollable.ensureVisible(
      context,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    );
  } else if (bottomRight.dy > viewport.size.height) {
    Scrollable.ensureVisible(
      context,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
  }
}

/// Computes deduplicated, non-overlapping selection rectangles for a paragraph.
///
/// Drops phantom boxes outside [rawSelection] (a workaround for SkParagraph
/// RTL partial-line metrics) and merges touching or duplicate boxes on the
/// same visual line to avoid double-painted highlights.
List<Rect> computeCleanSelectionRects(
  RenderEditable editable,
  TextSelection rawSelection,
  Size size,
) {
  if (!editable.hasSize || !rawSelection.isValid || rawSelection.isCollapsed) {
    return const <Rect>[];
  }

  final selStart = rawSelection.start;
  final selEnd = rawSelection.end;
  final bounds = Rect.fromLTWH(
    0,
    0,
    math.min(size.width, editable.size.width),
    math.min(size.height, editable.size.height),
  );
  final boxes = editable.getBoxesForSelection(rawSelection);
  if (boxes.isEmpty) return const <Rect>[];

  final validRects = <Rect>[];
  for (final box in boxes) {
    final clipped = box.toRect().intersect(bounds);
    if (clipped.isEmpty || clipped.width <= 0.01 || clipped.height <= 0.01) {
      continue;
    }
    final centerGlobal = editable.localToGlobal(clipped.center);
    final pos = editable.getPositionForPoint(centerGlobal);
    if (pos.offset < selStart || pos.offset > selEnd) {
      continue;
    }
    validRects.add(clipped);
  }
  return mergeSelectionRects(validRects);
}

/// Merges overlapping or adjacent [rects] belonging to the same visual line
/// while preserving gaps between disjoint spans.
List<Rect> mergeSelectionRects(List<Rect> rects) {
  if (rects.length <= 1) return rects;

  final sortedByTop = List<Rect>.from(rects)
    ..sort((a, b) {
      final topCmp = a.top.compareTo(b.top);
      return topCmp != 0 ? topCmp : a.left.compareTo(b.left);
    });

  final lines = <List<Rect>>[];
  for (final rect in sortedByTop) {
    List<Rect>? targetLine;
    for (final line in lines) {
      final ref = line.first;
      final overlap =
          math.min(ref.bottom, rect.bottom) - math.max(ref.top, rect.top);
      final minHeight = math.min(ref.height, rect.height);
      if (overlap > minHeight * 0.5) {
        targetLine = line;
        break;
      }
    }
    if (targetLine != null) {
      targetLine.add(rect);
    } else {
      lines.add(<Rect>[rect]);
    }
  }

  final merged = <Rect>[];
  for (final line in lines) {
    line.sort((a, b) => a.left.compareTo(b.left));
    var current = line.first;
    for (var i = 1; i < line.length; i++) {
      final next = line[i];
      if (next.left <= current.right + 0.75) {
        current = Rect.fromLTRB(
          current.left,
          math.min(current.top, next.top),
          math.max(current.right, next.right),
          math.max(current.bottom, next.bottom),
        );
      } else {
        merged.add(current);
        current = next;
      }
    }
    merged.add(current);
  }
  return merged;
}
