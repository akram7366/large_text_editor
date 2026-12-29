import 'package:meta/meta.dart';

/// A logical character position within a document.
///
/// Combines a stable [paragraphId] with a zero-based character [offset] in
/// that paragraph's plain text (excluding internal sentinels).
@immutable
class DocPosition {
  /// Creates a [DocPosition] at [offset] within [paragraphId].
  const DocPosition({required this.paragraphId, required this.offset});

  /// Stable identifier of the paragraph containing this position.
  final int paragraphId;

  /// Zero-based character offset within the paragraph's logical text.
  final int offset;

  @override
  bool operator ==(Object other) =>
      other is DocPosition &&
      other.paragraphId == paragraphId &&
      other.offset == offset;

  @override
  int get hashCode => Object.hash(paragraphId, offset);
}

/// A selection range spanning one or more paragraphs from [base] to [extent].
///
/// [base] is the anchor where the selection started and may come after
/// [extent] in document order when selecting backwards.
@immutable
class DocSelection {
  /// Creates a [DocSelection] from [base] to [extent].
  const DocSelection({required this.base, required this.extent});

  /// Anchor position where the selection started.
  final DocPosition base;

  /// Movable end position of the selection.
  final DocPosition extent;

  @override
  bool operator ==(Object other) =>
      other is DocSelection && other.base == base && other.extent == extent;

  @override
  int get hashCode => Object.hash(base, extent);
}

/// A [DocSelection] ordered so [start] always precedes or equals [end].
@immutable
class NormalizedDocSelection {
  /// Creates a [NormalizedDocSelection] with resolved paragraph indices.
  const NormalizedDocSelection({
    required this.start,
    required this.end,
    required this.startIndex,
    required this.endIndex,
  });

  /// Earlier endpoint in document order.
  final DocPosition start;

  /// Later endpoint in document order.
  final DocPosition end;

  /// Index of [start]'s paragraph in the controller's paragraph list.
  final int startIndex;

  /// Index of [end]'s paragraph in the controller's paragraph list.
  final int endIndex;

  /// Whether [start] and [end] refer to the same position.
  bool get isCollapsed => startIndex == endIndex && start.offset == end.offset;

  @override
  bool operator ==(Object other) =>
      other is NormalizedDocSelection &&
      other.start == start &&
      other.end == end &&
      other.startIndex == startIndex &&
      other.endIndex == endIndex;

  @override
  int get hashCode => Object.hash(start, end, startIndex, endIndex);
}

/// Character range to highlight inside a single paragraph.
@immutable
class ParagraphHighlightRange {
  /// Creates a highlight range from [start] (inclusive) to [end] (exclusive).
  const ParagraphHighlightRange({
    required this.start,
    required this.end,
    this.isInteriorEmpty = false,
  });

  /// Inclusive start character offset.
  final int start;

  /// Exclusive end character offset.
  final int end;

  /// Whether this is an empty paragraph strictly between the first and last
  /// paragraphs of a multi-paragraph selection.
  final bool isInteriorEmpty;

  @override
  bool operator ==(Object other) =>
      other is ParagraphHighlightRange &&
      other.start == start &&
      other.end == end &&
      other.isInteriorEmpty == isInteriorEmpty;

  @override
  int get hashCode => Object.hash(start, end, isInteriorEmpty);
}
