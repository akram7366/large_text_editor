/// @docImport '../widgets/large_text_editor.dart';
library;

import 'dart:ui';

import 'package:meta/meta.dart';

/// How buttons are displayed in the default floating selection toolbar.
enum LargeTextToolbarDisplayMode {
  /// Displays text labels only.
  text,

  /// Displays icons only, using [LargeTextEditorLabels] for tooltips and
  /// semantics.
  icons,

  /// Displays icons alongside text labels.
  iconsAndText,
}

/// Button labels for the floating cross-paragraph selection toolbar.
@immutable
class LargeTextEditorLabels {
  /// Creates a set of toolbar labels.
  const LargeTextEditorLabels({
    required this.copy,
    required this.cut,
    required this.paste,
    required this.delete,
    required this.selectAll,
    this.share = 'Share',
  });

  /// Arabic toolbar labels.
  const LargeTextEditorLabels.arabic()
    : copy = 'نسخ',
      cut = 'قص',
      paste = 'لصق',
      delete = 'حذف',
      selectAll = 'تحديد الكل',
      share = 'مشاركة';

  /// English toolbar labels.
  const LargeTextEditorLabels.english()
    : copy = 'Copy',
      cut = 'Cut',
      paste = 'Paste',
      delete = 'Delete',
      selectAll = 'Select all',
      share = 'Share';

  /// Returns default labels for [direction] (Arabic for RTL, English for LTR).
  factory LargeTextEditorLabels.forDirection(TextDirection direction) {
    return direction == TextDirection.rtl
        ? const LargeTextEditorLabels.arabic()
        : const LargeTextEditorLabels.english();
  }

  /// Label for the copy button.
  final String copy;

  /// Label for the cut button.
  final String cut;

  /// Label for the paste button.
  final String paste;

  /// Label for the delete button.
  final String delete;

  /// Label for the select-all button.
  final String selectAll;

  /// Label for the share button, shown when [LargeTextEditor.onShare] is set.
  final String share;

  /// Returns a copy of these labels with the given fields replaced.
  LargeTextEditorLabels copyWith({
    String? copy,
    String? cut,
    String? paste,
    String? delete,
    String? selectAll,
    String? share,
  }) {
    return LargeTextEditorLabels(
      copy: copy ?? this.copy,
      cut: cut ?? this.cut,
      paste: paste ?? this.paste,
      delete: delete ?? this.delete,
      selectAll: selectAll ?? this.selectAll,
      share: share ?? this.share,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LargeTextEditorLabels &&
      other.copy == copy &&
      other.cut == cut &&
      other.paste == paste &&
      other.delete == delete &&
      other.selectAll == selectAll &&
      other.share == share;

  @override
  int get hashCode => Object.hash(copy, cut, paste, delete, selectAll, share);
}
