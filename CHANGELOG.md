## 0.0.1

* Initial release of `large_text_editor`.
* Virtualized multi-paragraph plain-text editor with lazy `TextEditingController` and `FocusNode` allocation.
* O(1) anchor jumping via `CustomScrollView.center`.
* Cross-paragraph touch, mouse, and keyboard selection with RTL/LTR teardrop handles and edge auto-scrolling.
* Optional per-paragraph BiDi direction auto-detection (`autoDetectDirection`).
* Customizable floating selection toolbar (`text`, `icons`, `iconsAndText`, `selectionToolbarBuilder`, `LargeTextEditorLabels`, and optional `onShare`).
