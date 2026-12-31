## 0.1.3

* **Changelog & package metadata:** Updated `CHANGELOG.md` with release notes for `0.1.2` and `0.1.3`.

## 0.1.2

* **Updated README, screenshots, and GIFs:** Replaced demo GIFs and screenshots with higher-resolution, smoother, uniform-aspect-ratio assets (`360×740` GIFs and `540×1110` WebP screenshots) and redesigned the `README.md` preview section using responsive `<p align="center">` layouts for consistent sizing across desktop and mobile.

## 0.1.1

* **Selection & lifecycle stability:** Fixed edge cases where clearing cross-paragraph selection mid-drag or unmounting the editor while dragging a handle could leave pointer input locked, keep edge auto-scrolling running, or throw a use-after-dispose error. Also clears collapsed pointer-drag selections cleanly, validates `setCrossSelection` paragraph IDs, and resets active drag state when the app moves to the background.
* **Focus, scroll & clipboard improvements:** Properly apply pre-mount `jumpToParagraph()` / `selectAll()` focus on attach, reset scroll offset when replacing the document via `controller.text = ...`, invalidate stale page-navigation callbacks on structural edits, and delegate `Ctrl/Cmd+V` to `pasteCrossSelection()` safely.
* **IME, keyboard & API hardening:** Preserved IME composing ranges when restoring paragraph sentinels, guarded Enter/Backspace interception during active IME composition, stopped hijacking `Alt+ArrowLeft/Right` on non-macOS platforms, restored `Select All` in the context menu on an empty first paragraph, restored fallback owner bindings in `ParagraphItem.detach()`, returned an unmodifiable view for `mountedItems`, added value equality (`==`/`hashCode`) to `NormalizedDocSelection`, and aligned the Flutter constraint in `pubspec.yaml` (`>=3.47.0`).
* **Documentation, screenshots & example app:** Added pub.dev screenshots and animated preview GIFs (`benchmark`, `bidi_demo`, `bidi_selection`) with `.pubignore`, documented `onChanged` usage alongside `addContentListener`, fixed macOS word-selection shortcut docs, and fixed controller disposal and per-frame selection character counting in the example app.
* **Expanded test coverage:** Added 7 new regression tests covering handle-drag cancellation, unmount safety, invalid selections, collapsed pointer drags, pre-mount jumps, document replacement scroll reset, and IME composition preservation.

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
