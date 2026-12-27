import 'package:large_text_editor/large_text_editor.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const LargeTextEditorExampleApp());
}

enum _DirectionMode { auto, ltr, rtl }

enum _ToolbarPreset { text, icons, iconsAndText, custom }

/// Example application demonstrating the features of `large_text_editor`.
class LargeTextEditorExampleApp extends StatelessWidget {
  const LargeTextEditorExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'LargeTextEditor Example',
      theme: ThemeData(colorSchemeSeed: Colors.purple, useMaterial3: true),
      home: const EditorDemoPage(),
    );
  }
}

class EditorDemoPage extends StatefulWidget {
  const EditorDemoPage({super.key});

  @override
  State<EditorDemoPage> createState() => _EditorDemoPageState();
}

class _EditorDemoPageState extends State<EditorDemoPage> {
  final LargeTextEditorController _controller = LargeTextEditorController(
    initialText: _kWelcomeText,
  );
  final ScrollController _scrollController = ScrollController();

  _DirectionMode _directionMode = _DirectionMode.auto;
  _ToolbarPreset _toolbarPreset = _ToolbarPreset.iconsAndText;
  bool _readOnly = false;
  double _fontSize = 18.0;
  int _paragraphCount = 3;
  int _selectedChars = 0;

  static const String _kWelcomeText =
      'Welcome to LargeTextEditor.\n'
      'Tap "Seed 5,000" to test virtualized scrolling and O(1) paragraph jumping, '
      'or select across paragraphs to try the floating toolbar and share action.\n'
      'Switch Direction to Auto BiDi, LTR, or RTL, and try Text, Icons, Icons+Text, or Custom toolbar modes.';

  @override
  void initState() {
    super.initState();
    _paragraphCount = _controller.paragraphCount;
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  TextDirection get _baseDirection => _directionMode == _DirectionMode.rtl
      ? TextDirection.rtl
      : TextDirection.ltr;

  bool get _autoDetect => _directionMode == _DirectionMode.auto;

  String get _directionLabel => switch (_directionMode) {
    _DirectionMode.auto => 'Auto BiDi',
    _DirectionMode.ltr => 'LTR',
    _DirectionMode.rtl => 'RTL',
  };

  String get _toolbarLabel => switch (_toolbarPreset) {
    _ToolbarPreset.text => 'Toolbar: Text',
    _ToolbarPreset.icons => 'Toolbar: Icons',
    _ToolbarPreset.iconsAndText => 'Toolbar: Icons+Text',
    _ToolbarPreset.custom => 'Toolbar: Custom',
  };

  LargeTextToolbarDisplayMode get _displayMode => switch (_toolbarPreset) {
    _ToolbarPreset.text => LargeTextToolbarDisplayMode.text,
    _ToolbarPreset.icons => LargeTextToolbarDisplayMode.icons,
    _ToolbarPreset.iconsAndText => LargeTextToolbarDisplayMode.iconsAndText,
    _ToolbarPreset.custom => LargeTextToolbarDisplayMode.text,
  };

  void _cycleDirectionMode() {
    setState(() {
      _directionMode = switch (_directionMode) {
        _DirectionMode.auto => _DirectionMode.ltr,
        _DirectionMode.ltr => _DirectionMode.rtl,
        _DirectionMode.rtl => _DirectionMode.auto,
      };
    });
  }

  void _cycleToolbarPreset() {
    setState(() {
      _toolbarPreset = switch (_toolbarPreset) {
        _ToolbarPreset.text => _ToolbarPreset.icons,
        _ToolbarPreset.icons => _ToolbarPreset.iconsAndText,
        _ToolbarPreset.iconsAndText => _ToolbarPreset.custom,
        _ToolbarPreset.custom => _ToolbarPreset.text,
      };
    });
  }

  void _seedLargeDocument() {
    _controller.text = List<String>.generate(5000, (i) {
      final number = i + 1;
      if (_autoDetect && i % 4 == 3) {
        return '($number) مثال على فقرة عربية تُكتشف تلقائياً من اليمين إلى اليسار داخل مستند ثنائي الاتجاه.';
      }
      if (_directionMode == _DirectionMode.rtl) {
        return '($number) فقرة تجريبية لاختبار الأداء والتحديد عبر الفقرات في الاتجاه من اليمين إلى اليسار.';
      }
      return '($number) Sample paragraph demonstrating lazy virtualization, '
          'cross-paragraph selection, and O(1) anchor jumping.';
    }).join('\n');
    setState(() => _selectedChars = 0);
  }

  Future<void> _showJumpDialog() async {
    final inputController = TextEditingController(
      text: '${(_paragraphCount / 2).round().clamp(1, _paragraphCount)}',
    );
    final target = await showDialog<int>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Jump to Paragraph'),
          content: TextField(
            controller: inputController,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Paragraph number (1 - $_paragraphCount)',
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (value) {
              Navigator.of(context).pop(int.tryParse(value.trim()));
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(context)
                    .pop(int.tryParse(inputController.text.trim()));
              },
              child: const Text('Jump'),
            ),
          ],
        );
      },
    );
    inputController.dispose();

    if (target != null && mounted) {
      _controller.jumpToParagraph((target - 1).clamp(0, _paragraphCount - 1));
    }
  }

  void _handleShare(String selectedText) {
    final preview = selectedText.length > 60
        ? '${selectedText.substring(0, 60)}...'
        : selectedText;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Share (${selectedText.length} chars): "$preview"'),
        ),
      );
  }

  Widget _buildCustomToolbar(
    BuildContext context,
    LargeTextEditorController controller,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final selectedLength = controller.getSelectedText().length;
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(24),
      color: scheme.inverseSurface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                '$selectedLength chars',
                style: TextStyle(
                  color: scheme.onInverseSurface,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Copy',
              icon: Icon(Icons.copy, size: 18, color: scheme.onInverseSurface),
              onPressed: () => controller.copyCrossSelection(),
            ),
            IconButton(
              tooltip: 'Share',
              icon: Icon(Icons.share, size: 18, color: scheme.onInverseSurface),
              onPressed: () {
                final text = controller.getSelectedText();
                controller.clearCrossSelection();
                if (text.isNotEmpty) _handleShare(text);
              },
            ),
            if (!_readOnly)
              IconButton(
                tooltip: 'Delete',
                icon: Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: scheme.errorContainer,
                ),
                onPressed: controller.deleteCrossSelection,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Large Text Editor'),
        actions: [
          IconButton(
            tooltip: _readOnly ? 'Switch to edit mode' : 'Switch to read-only',
            icon: Icon(_readOnly ? Icons.lock : Icons.edit_outlined),
            onPressed: () => setState(() => _readOnly = !_readOnly),
          ),
          IconButton(
            tooltip: 'Jump to paragraph',
            icon: const Icon(Icons.my_location),
            onPressed: _showJumpDialog,
          ),
          IconButton(
            tooltip: 'Select all',
            icon: const Icon(Icons.select_all),
            onPressed: _controller.selectAll,
          ),
          IconButton(
            tooltip: 'Clear document',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () {
              _controller.clear();
              setState(() => _selectedChars = 0);
            },
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                ActionChip(
                  avatar: const Icon(
                    Icons.format_textdirection_l_to_r,
                    size: 18,
                  ),
                  label: Text(_directionLabel),
                  onPressed: _cycleDirectionMode,
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.tune, size: 18),
                  label: Text(_toolbarLabel),
                  onPressed: _cycleToolbarPreset,
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.playlist_add, size: 18),
                  label: const Text('Seed 5,000'),
                  onPressed: _seedLargeDocument,
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Decrease font size',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.text_decrease, size: 18),
                  onPressed: _fontSize > 12
                      ? () => setState(() => _fontSize -= 2)
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    '${_fontSize.round()}pt',
                    style: theme.textTheme.labelMedium,
                  ),
                ),
                IconButton.outlined(
                  tooltip: 'Increase font size',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.text_increase, size: 18),
                  onPressed: _fontSize < 34
                      ? () => setState(() => _fontSize += 2)
                      : null,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: LargeTextEditor(
              controller: _controller,
              scrollController: _scrollController,
              textDirection: _baseDirection,
              autoDetectDirection: _autoDetect,
              readOnly: _readOnly,
              hintText: 'Start typing here...',
              style: TextStyle(fontSize: _fontSize, height: 1.55),
              paragraphSpacing: 0.0,
              toolbarDisplayMode: _displayMode,
              toolbarLabels: const LargeTextEditorLabels.english(),
              autoScrollSpeed: 28,
              selectionToolbarBuilder: _toolbarPreset == _ToolbarPreset.custom
                  ? _buildCustomToolbar
                  : null,
              onShare: _handleShare,
              onParagraphCountChanged: (count) {
                setState(() => _paragraphCount = count);
              },
              onSelectionChanged: (selection) {
                setState(() {
                  _selectedChars = selection == null
                      ? 0
                      : _controller.getSelectedText().length;
                });
              },
            ),
          ),
          Container(
            color: theme.colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Text(
                  '$_paragraphCount ${_paragraphCount == 1 ? 'paragraph' : 'paragraphs'}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(width: 16),
                if (_selectedChars > 0)
                  Text(
                    'Selected: $_selectedChars chars',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                const Spacer(),
                if (_readOnly)
                  Text(
                    'Read-only',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.secondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
