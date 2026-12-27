import 'package:material_ui/material_ui.dart';

import '../models/doc_selection.dart';
import '../models/paragraph_item.dart';
import '../utils/selection_geometry.dart';

/// Paints a single-pass selection highlight behind a [ParagraphItem].
class ParagraphSelectionPainter extends CustomPainter {
  /// Creates a paragraph selection painter.
  const ParagraphSelectionPainter({
    required this.item,
    required this.range,
    required this.textDirection,
    required this.color,
    this.textStyle,
    this.textAlign = TextAlign.start,
  });

  /// Paragraph whose rendered text geometry supplies the highlight boxes.
  final ParagraphItem item;

  /// Character range to highlight inside [item].
  final ParagraphHighlightRange range;

  /// Resolved reading direction of the paragraph.
  final TextDirection textDirection;

  /// Fill color for the selection highlight.
  final Color color;

  /// Text style tracked to trigger repaints when metrics change.
  final TextStyle? textStyle;

  /// Text alignment tracked to trigger repaints when layout shifts.
  final TextAlign textAlign;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;

    if (range.isInteriorEmpty) {
      final left = textDirection == TextDirection.rtl ? size.width - 10 : 0.0;
      canvas.drawRect(Rect.fromLTWH(left, 0, 10, size.height), paint);
      return;
    }

    final editable = item.findRenderEditable();
    final rawSelection = item.rawSelectionForLogicalRange(
      range.start,
      range.end,
    );
    if (editable == null || !editable.hasSize || rawSelection == null) return;

    final rects = computeCleanSelectionRects(editable, rawSelection, size);
    if (rects.isEmpty) return;

    final path = Path()..fillType = PathFillType.nonZero;
    for (final rect in rects) {
      path.addRect(rect);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant ParagraphSelectionPainter oldDelegate) {
    return oldDelegate.item != item ||
        oldDelegate.range != range ||
        oldDelegate.textDirection != textDirection ||
        oldDelegate.color != color ||
        oldDelegate.textStyle != textStyle ||
        oldDelegate.textAlign != textAlign;
  }
}

/// Paints an outward-leaning teardrop selection handle anchored at [tipX].
class SelectionHandlePainter extends CustomPainter {
  /// Creates a teardrop handle painter.
  const SelectionHandlePainter({
    required this.leanRight,
    required this.tipX,
    required this.color,
  });

  /// Whether the teardrop body extends to the right of [tipX].
  final bool leanRight;

  /// Horizontal coordinate of the handle tip in local canvas coordinates.
  final double tipX;

  /// Fill color of the handle.
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const radius = 11.0;
    const tipY = 6.0;

    final circleCenterX = leanRight ? tipX + radius : tipX - radius;
    final circleCenterY = tipY + radius;
    final circle = Rect.fromCircle(
      center: Offset(circleCenterX, circleCenterY),
      radius: radius,
    );
    final cornerRect = leanRight
        ? Rect.fromLTWH(tipX, tipY, radius, radius)
        : Rect.fromLTWH(tipX - radius, tipY, radius, radius);

    final path = Path()
      ..addOval(circle)
      ..addRect(cornerRect);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant SelectionHandlePainter oldDelegate) {
    return oldDelegate.leanRight != leanRight ||
        oldDelegate.tipX != tipX ||
        oldDelegate.color != color;
  }
}
