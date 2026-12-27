# large_text_editor_example

Interactive Flutter demo showcasing `large_text_editor`:

- **Seed 5,000 paragraphs** to test virtualized scrolling and memory efficiency.
- **Jump to paragraph** for O(1) anchor navigation.
- **Direction modes**: Auto BiDi (`FIRSTSTRONG_LTR`), LTR, and RTL.
- **Toolbar modes**: Text, Icons, Icons+Text, and a custom `selectionToolbarBuilder`.
- **Share action**: `onShare` callback previewing the selected plain text.
- **Read-only mode** and dynamic font sizing.

## Running the Example

```sh
cd example
flutter run
```
