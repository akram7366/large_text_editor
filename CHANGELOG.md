## 0.1.0

* **Mobile Web input fixes:** Fixed pressing Enter on empty paragraphs on mobile browsers (Android Chrome / iOS Safari) so it reliably inserts a new paragraph instead of merging with the previous line, while preserving soft-keyboard Backspace merging and IME composition.
* **Mobile Web selection promotion:** Automatically promote delayed browser `selectionchange` and `PointerCancelEvent` touch selections to cross-paragraph teardrop handles and the custom floating toolbar, suppressing conflicting native overlays.
* **Safer Web clipboard handling:** Catch non-`PlatformException` clipboard rejections safely on web browsers without interrupting editing.
* **Interactive benchmark & Live Web Demo:** Added an interactive `LargeTextEditor` vs `Standard TextField` benchmark page (`1k`–`50k` paragraphs) and richer bilingual Arabic/English sample documents in the example app, plus a hosted Live Web Demo link and pub.dev badges in `README.md`.
* **Expanded test coverage:** Added regression tests covering mobile web Enter/Backspace handling, stray sentinel stripping, and cross-paragraph selection promotion.

## 0.0.1

* Initial release of `large_text_editor`.
* Virtualized multi-paragraph plain-text editor with lazy `TextEditingController` and `FocusNode` allocation.
* O(1) anchor jumping via `CustomScrollView.center`.
* Cross-paragraph touch, mouse, and keyboard selection with RTL/LTR teardrop handles and edge auto-scrolling.
* Optional per-paragraph BiDi direction auto-detection (`autoDetectDirection`).
* Customizable floating selection toolbar (`text`, `icons`, `iconsAndText`, `selectionToolbarBuilder`, `LargeTextEditorLabels`, and optional `onShare`).
