# large_text_editor

[![pub package](https://img.shields.io/pub/v/large_text_editor.svg)](https://pub.dev/packages/large_text_editor)
[![pub points](https://img.shields.io/pub/points/large_text_editor)](https://pub.dev/packages/large_text_editor/score)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A virtualized multi-paragraph plain-text editor for Flutter, built for documents with thousands or tens of thousands of paragraphs.

**[Try the Live Web Demo](https://large-text-editor.akram7366.workers.dev/)** — test 5,000–50,000 paragraphs, Auto BiDi (RTL/LTR), cross-paragraph selection, and an interactive **`LargeTextEditor` vs `TextField`** benchmark directly in your browser.

Standard Flutter `TextField` widgets lay out the entire document inside a single `RenderParagraph`, which degrades quickly as text grows. `large_text_editor` renders each paragraph lazily inside a centered `CustomScrollView`, allocating `TextEditingController` and `FocusNode` instances only for visible paragraphs while preserving cross-paragraph editing, selection, and keyboard navigation.

## Preview

<table>
  <thead>
    <tr>
      <th align="center" width="33%"><code>LargeTextEditor</code> vs <code>TextField</code></th>
      <th align="center" width="33%">Cross-Paragraph Selection</th>
      <th align="center" width="33%">Per-Paragraph Auto BiDi</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td align="center"><img src="https://raw.githubusercontent.com/akram7366/large_text_editor/main/screenshots/benchmark.gif" width="220" alt="Benchmark demo" /></td>
      <td align="center"><img src="https://raw.githubusercontent.com/akram7366/large_text_editor/main/screenshots/selection_demo.gif" width="220" alt="Cross-paragraph selection demo" /></td>
      <td align="center"><img src="https://raw.githubusercontent.com/akram7366/large_text_editor/main/screenshots/bidi_demo.gif" width="220" alt="Auto BiDi demo" /></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr>
      <th align="center" width="50%">15,000 Paragraphs Benchmark</th>
      <th align="center" width="50%">English &amp; Arabic Selection</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td align="center"><img src="https://raw.githubusercontent.com/akram7366/large_text_editor/main/screenshots/benchmark.webp" width="240" alt="LargeTextEditor 28ms vs Standard TextField 11085ms on 15k lines" /></td>
      <td align="center"><img src="https://raw.githubusercontent.com/akram7366/large_text_editor/main/screenshots/bidi_selection.webp" width="240" alt="Cross-paragraph selection across English and Arabic with custom toolbar" /></td>
    </tr>
  </tbody>
</table>

## Features

- **Virtualized paragraph lifecycle** — Off-screen paragraphs store only their plain `String` and `TextSelection`. Controllers and focus nodes are created on mount and disposed on unmount.
- **Instant paragraph jumping** — Jump directly to any paragraph (`controller.jumpToParagraph(index)`) without lagging or laying out intermediate text (ideal for search results, bookmarks, or chapters).
- **Cross-paragraph selection** — Long-press drag, mouse drag, and keyboard selection across paragraphs with RTL/LTR teardrop handles and edge auto-scrolling.
- **Per-paragraph BiDi detection** — Optional `autoDetectDirection` matches Android `FIRSTSTRONG_LTR` behavior, automatically aligning mixed Arabic/Hebrew and English/Latin paragraphs without rebuilding siblings.
- **Customizable selection toolbar** — Switch between `text`, `icons`, and `iconsAndText` display modes, localize labels via `LargeTextEditorLabels`, wire up an optional `onShare` button, or supply a custom `selectionToolbarBuilder`.
- **Paragraph splitting & merging** — Enter and multi-line paste split paragraphs; Backspace at offset 0 (including Android/iOS soft keyboards) and Forward Delete at paragraph end merge adjacent paragraphs seamlessly.
- **Full keyboard navigation** — Supports Arrow keys (preserving horizontal column across wrapped and empty lines), `Shift+Arrow`, `Ctrl/Cmd+Home/End`, `PageUp/PageDown`, `Escape`, and clipboard shortcuts.

## Installation

Add `large_text_editor` to your `pubspec.yaml`:

```yaml
dependencies:
  large_text_editor: ^0.1.1
```

Then run:

```sh
flutter pub get
```

## Quick Start

```dart
import 'package:large_text_editor/large_text_editor.dart';
import 'package:material_ui/material_ui.dart';

class NotesPage extends StatefulWidget {
  const NotesPage({super.key});

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  final _controller = LargeTextEditorController(
    initialText: 'Chapter 1\n\nStart writing your manuscript here.',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LargeTextEditor(
          controller: _controller,
          hintText: 'Start typing...',
          style: const TextStyle(fontSize: 18, height: 1.55),
          toolbarDisplayMode: LargeTextToolbarDisplayMode.iconsAndText,
          onChanged: (text) {
            debugPrint('Document length: ${text.length}');
          },
          onShare: (selectedText) {
            // Forward selectedText to share_plus or a custom share sheet.
          },
          onParagraphCountChanged: (count) {
            debugPrint('Paragraphs: $count');
          },
        ),
      ),
    );
  }
}
```

## Listening to Changes & Very Large Documents

### Basic usage with `onChanged`

For small to medium documents, pass `onChanged` just like a standard Flutter `TextField` to receive the full document text whenever it changes:

```dart
LargeTextEditor(
  controller: _controller,
  onChanged: (fullText) {
    // Handle updated document text.
  },
)
```

### Very large documents (recommended: `addContentListener`)

> **Performance note:** `onChanged` joins every paragraph into a single `String` on every keystroke. If your document can grow to thousands or tens of thousands of paragraphs, omit `onChanged` and attach a lightweight content listener with a debounce timer, reading `controller.text` only when saving:

```dart
@override
void initState() {
  super.initState();
  _controller.addContentListener(_scheduleAutoSave);
}

void _scheduleAutoSave() {
  _debounceTimer?.cancel();
  _debounceTimer = Timer(const Duration(seconds: 2), () {
    final fullText = _controller.text;
    saveDraft(fullText);
  });
}

@override
void dispose() {
  _debounceTimer?.cancel();
  _controller.removeContentListener(_scheduleAutoSave);
  _controller.dispose();
  super.dispose();
}
```

### Jumping directly to a paragraph

```dart
// Jump straight to paragraph 5,000 instantly.
_controller.jumpToParagraph(5000, logicalOffset: 0);
```

## BiDi & RTL/LTR Support

Set `autoDetectDirection: true` to detect each paragraph's direction from its first strong directional character (Unicode first-strong heuristic, matching Android `FIRSTSTRONG_LTR`):

```dart
LargeTextEditor(
  controller: _controller,
  autoDetectDirection: true,
  textDirection: TextDirection.ltr, // Base layout & default toolbar labels
)
```

For fixed-direction documents, leave `autoDetectDirection: false` and pass `textDirection: TextDirection.rtl` or `TextDirection.ltr`.

## Customizing the Selection Toolbar

### Built-in display modes & labels

```dart
LargeTextEditor(
  controller: _controller,
  toolbarDisplayMode: LargeTextToolbarDisplayMode.icons, // text | icons | iconsAndText
  toolbarLabels: const LargeTextEditorLabels.english(), // or .arabic(), or custom
  toolbarBackgroundColor: Colors.grey.shade900,
  toolbarTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
  onShare: (selectedText) {
    // Share selectedText
  },
)
```

### Custom toolbar widget

Use `selectionToolbarBuilder` to replace the default floating toolbar completely. The returned widget is cached across scroll frames and hidden automatically while dragging selection handles:

```dart
LargeTextEditor(
  controller: _controller,
  selectionToolbarBuilder: (context, controller) {
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy),
            onPressed: () => controller.copyCrossSelection(),
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: controller.deleteCrossSelection,
          ),
        ],
      ),
    );
  },
)
```

## Keyboard Shortcuts

| Shortcut | Behavior |
| --- | --- |
| `ArrowUp` / `ArrowDown` | Move across lines and paragraphs, preserving horizontal column |
| `ArrowLeft` / `ArrowRight` | Step across paragraph boundaries at start/end |
| `Shift` + Arrow keys | Extend or shrink selection across paragraphs |
| `Ctrl` + `Shift` + `ArrowLeft`/`ArrowRight` (`Option` + `Shift` on macOS) | Extend cross-paragraph selection by word |
| `PageUp` / `PageDown` (`+ Shift`) | Navigate or extend selection by viewport page |
| `Ctrl` + `Home`/`End` (`Cmd` + `Up`/`Down` on macOS) | Jump or extend selection to start/end of document |
| `Ctrl`/`Cmd` + `A` | Select entire document instantly |
| `Ctrl`/`Cmd` + `C` / `X` / `V` | Copy, cut, or paste across paragraphs |
| `Backspace` at offset 0 / `Delete` at paragraph end | Merge with previous or next paragraph |
| `Escape` | Collapse active cross-paragraph selection |

## Main API Overview

### `LargeTextEditor`

| Property | Type | Description |
| --- | --- | --- |
| `controller` | `LargeTextEditorController?` | External document controller (created internally if omitted) |
| `initialText` | `String?` | Initial document text when `controller` is `null` |
| `scrollController` | `ScrollController?` | External scroll controller for the underlying `CustomScrollView` |
| `textDirection` | `TextDirection?` | Base text direction, padding resolution, and default toolbar labels |
| `autoDetectDirection` | `bool` | Per-paragraph BiDi auto-detection (`FIRSTSTRONG_LTR`) |
| `textAlign` | `TextAlign` | Horizontal text alignment for paragraphs |
| `style` / `hintStyle` | `TextStyle?` | Paragraph and placeholder text styles |
| `hintText` | `String?` | Placeholder shown when the document has a single empty paragraph |
| `cursorColor` / `selectionColor` / `selectionHandleColor` | `Color?` | Caret, highlight, and handle colors |
| `backgroundColor` | `Color?` | Editor viewport background color |
| `padding` | `EdgeInsetsGeometry` | Padding around the document content |
| `paragraphSpacing` | `double` | Vertical spacing between paragraphs |
| `bottomTapAreaHeight` | `double` | Tappable area below the last paragraph (`0` to disable) |
| `readOnly` | `bool` | Disables editing while keeping scrolling, selection, copy, and share |
| `autofocus` | `bool` | Focuses the first paragraph once on initial mount |
| `enableInteractiveSelection` | `bool` | Enables or disables text selection |
| `promoteSingleParagraphSelection` | `bool` | Promotes single-paragraph selection to cross-paragraph handles on pointer up |
| `autoScrollSpeed` | `double` | Max edge auto-scroll speed in logical pixels per 16ms tick during handle/selection drag (`0` disables it) |
| `toolbarDisplayMode` | `LargeTextToolbarDisplayMode` | `text`, `icons`, or `iconsAndText` |
| `toolbarLabels` | `LargeTextEditorLabels?` | Custom button labels (defaults to English for LTR, Arabic for RTL) |
| `selectionToolbarBuilder` | `LargeTextSelectionToolbarBuilder?` | Custom floating toolbar builder |
| `onShare` | `ValueChanged<String>?` | Enables the Share button and receives selected plain text |
| `onChanged` | `ValueChanged<String>?` | Invoked with full document text on changes |
| `onParagraphCountChanged` | `ValueChanged<int>?` | Invoked when paragraph count changes |
| `onSelectionChanged` | `ValueChanged<DocSelection?>?` | Invoked when cross-paragraph selection changes |

### `LargeTextEditorController`

- `text` — Get or replace the full document plain text.
- `paragraphs` — Unmodifiable view of all `ParagraphItem`s in document order.
- `paragraphCount` — Total number of paragraphs.
- `clear()` — Resets the document to a single empty paragraph.
- `jumpToParagraph(index, {logicalOffset})` — Instantly jump to and focus any paragraph.
- `selectAll()` / `clearCrossSelection()` / `getSelectedText()` — Cross-paragraph selection control.
- `copyCrossSelection()` / `cutCrossSelection()` / `pasteCrossSelection()` / `deleteCrossSelection()` / `replaceCrossSelection(text)` — Clipboard and selection edits.
- `addContentListener(cb)` / `removeContentListener(cb)` — Lightweight edit notifications without joining the full document text.

## Example

Try the [Live Web Demo](https://large-text-editor.akram7366.workers.dev/) in your browser, or run the [example](example/lib/main.dart) app locally for an interactive showcase covering large document seeding, an interactive **`LargeTextEditor` vs `TextField`** benchmark, instant paragraph jumping, BiDi auto-detection, toolbar display modes, custom toolbars, sharing, and read-only mode.
