# large_text_editor_example

Interactive Flutter demo showcasing `large_text_editor` — **[Try the Live Web Demo](https://large-text-editor.akram7366.workers.dev/)**:

- **Seed 5,000 paragraphs** to test virtualized scrolling and memory efficiency.
- **`vs TextField` benchmark** comparing `LargeTextEditor` against Flutter's default multi-line `TextField` across 1k–50k paragraphs.
- **Jump to paragraph** to move straight to any section or line instantly.
- **Direction modes**: Auto BiDi (`FIRSTSTRONG_LTR`), LTR, and RTL.
- **Toolbar modes**: Text, Icons, Icons+Text, and a custom `selectionToolbarBuilder`.
- **Share action**: `onShare` callback previewing the selected plain text.
- **Read-only mode** and dynamic font sizing.

## Running the Example

```sh
cd example
flutter run
```
