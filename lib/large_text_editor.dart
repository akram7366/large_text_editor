/// A virtualized multi-paragraph text editor for Flutter.
///
/// Renders large plain-text documents lazily by mounting editors only for
/// visible paragraphs, with O(1) anchor jumps, cross-paragraph selection, and
/// optional per-paragraph BiDi direction detection.
library;

export 'src/controller/large_text_editor_controller.dart'
    show LargeTextEditorController;
export 'src/models/doc_selection.dart'
    show
        DocPosition,
        DocSelection,
        NormalizedDocSelection,
        ParagraphHighlightRange;
export 'src/models/paragraph_item.dart' show ParagraphItem;
export 'src/models/toolbar_labels.dart'
    show LargeTextEditorLabels, LargeTextToolbarDisplayMode;
export 'src/utils/bidi_utils.dart' show detectParagraphDirection;
export 'src/utils/paragraph_input_formatter.dart' show SplitParagraphCallback;
export 'src/utils/selection_geometry.dart'
    show computeCleanSelectionRects, mergeSelectionRects;
export 'src/widgets/cross_selection_overlay.dart'
    show LargeTextEditorKeys, LargeTextSelectionToolbarBuilder;
export 'src/widgets/large_text_editor.dart' show LargeTextEditor;
export 'src/widgets/paragraph_field.dart' show ParagraphField;
