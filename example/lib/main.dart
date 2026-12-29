import 'package:large_text_editor/large_text_editor.dart';
import 'package:material_ui/material_ui.dart';

import 'comparison_page.dart';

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
  int _paragraphCount = 4;
  int _selectedChars = 0;

  static const String _kWelcomeText =
      'LargeTextEditor — Live Playground\n'
      'Built for long-form manuscripts, books, and logs with tens of thousands of paragraphs. '
      'Tap "Seed 5,000" to load a full multi-chapter draft, or tap "vs TextField" to benchmark against Flutter\'s built-in TextField.\n'
      'يدعم المحرر النصوص العربية والإنجليزية معاً مع اكتشاف تلقائي لاتجاه كل فقرة (Auto BiDi)، وتحديد سلس عبر الفقرات بمقابض مخصصة وشريط أدوات قابل للتخصيص.\n'
      'Try selecting across the English and Arabic paragraphs above, switching toolbar presets, or jumping straight to any paragraph instantly.';

  static const List<String> _kEnglishParagraphs = <String>[
    'Long-form writers, editors, and researchers routinely work with drafts spanning hundreds of thousands of words. Keeping only visible paragraphs mounted lets the viewport open massive files instantaneously while maintaining smooth 60fps scrolling.',
    'The train slowed as it crossed the iron bridge over the river, its warm cabin lights flickering against the winter mist. Somewhere in the third carriage, an unfinished manuscript lay open beside a cooling cup of coffee.',
    'Standard multi-line inputs lay out an entire document inside a single RenderParagraph. Every keystroke or resize forces expensive text measurement across off-screen lines, causing visible jank on mobile and web browsers.',
    'By anchoring the viewport directly at the target paragraph, jumping straight to paragraph 4,000 happens instantly without laying out the thousands of paragraphs above it.',
    'Selection across virtualized boundaries requires coordinating logical document offsets, clean per-line highlight geometry, edge auto-scrolling, and clipboard operations without leaking internal state.',
    'Outside the study window, rain traced thin silver lines down the glass while the cursor waited patiently at the start of a new chapter—ready for the next five thousand words.',
  ];

  static const List<String> _kArabicParagraphs = <String>[
    'عند تحرير الكتب والروايات والمقالات الطويلة، يعتمد الأداء السلس على بناء الفقرات الظاهرة على الشاشة فقط دون إرهاق الذاكرة أو تجميد واجهة المستخدم أثناء الكتابة والتنقل السريع.',
    'في زاوية هادئة من المكتبة القديمة، كانت صفحات المخطوطة تمتد أمام الكاتب كطريق طويل لا ينتهي، تتجاور فيه الأفكار والملاحظات بين العربية والإنجليزية في انسجام تام.',
    'يتعرّف المحرر تلقائياً على اتجاه كل فقرة وفق أول حرف قوي فيها (FIRSTSTRONG)، فتصطف الفقرات العربية من اليمين إلى اليسار والفقرات الإنجليزية من اليسار إلى اليمين دون إعادة بناء بقية المستند.',
    'مهما بلغ طول المستند — سواء خمسة آلاف فقرة أو خمسين ألفاً — يظل القفز إلى أي فصل أو تحديد نص يمتد عبر عشرات الصفحات سريعاً ومستقراً على الهاتف وسطح المكتب والويب.',
  ];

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
      final chapter = (i ~/ 25) + 1;
      final offsetInChapter = i % 25;

      if (offsetInChapter == 24) {
        return '';
      }
      if (offsetInChapter == 0) {
        if (_directionMode == _DirectionMode.rtl ||
            (_autoDetect && chapter.isEven)) {
          return 'الفصل $chapter — مسودة مستند طويل للأداء العالي';
        }
        return 'Chapter $chapter — Writing at Scale ($number)';
      }

      if (_directionMode == _DirectionMode.rtl) {
        final body = _kArabicParagraphs[i % _kArabicParagraphs.length];
        return '($number) $body';
      }
      if (_autoDetect && offsetInChapter % 3 == 0) {
        final body = _kArabicParagraphs[i % _kArabicParagraphs.length];
        return '($number) $body';
      }
      final body = _kEnglishParagraphs[i % _kEnglishParagraphs.length];
      return '($number) $body';
    }).join('\n');
    setState(() => _selectedChars = 0);
  }

  int _selectedCharCount(LargeTextEditorController controller) {
    final norm = controller.getNormalizedCrossSelection();
    if (norm == null) return 0;
    final paragraphs = controller.paragraphs;
    var total = 0;
    for (var i = norm.startIndex; i <= norm.endIndex; i++) {
      final len = paragraphs[i].text.length;
      final start = i == norm.startIndex ? norm.start.offset.clamp(0, len) : 0;
      final end = i == norm.endIndex ? norm.end.offset.clamp(0, len) : len;
      if (start < end) {
        total += end - start;
      }
      if (i < norm.endIndex) {
        total += 1;
      }
    }
    return total;
  }

  Future<void> _showJumpDialog() async {
    final target = await showDialog<int>(
      context: context,
      builder: (context) => _JumpToParagraphDialog(
        paragraphCount: _paragraphCount,
        initialTarget: (_paragraphCount / 2).round().clamp(1, _paragraphCount),
      ),
    );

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
    final selectedLength = _selectedCharCount(controller);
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
                ActionChip(
                  avatar: const Icon(Icons.speed, size: 18),
                  label: const Text('vs TextField'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const EditorComparisonPage(),
                      ),
                    );
                  },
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
            child:  LargeTextEditor(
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
                final nextChars = selection == null
                    ? 0
                    : _selectedCharCount(_controller);
                if (nextChars != _selectedChars) {
                  setState(() => _selectedChars = nextChars);
                }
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

class _JumpToParagraphDialog extends StatefulWidget {
  const _JumpToParagraphDialog({
    required this.paragraphCount,
    required this.initialTarget,
  });

  final int paragraphCount;
  final int initialTarget;

  @override
  State<_JumpToParagraphDialog> createState() => _JumpToParagraphDialogState();
}

class _JumpToParagraphDialogState extends State<_JumpToParagraphDialog> {
  late final TextEditingController _inputController;

  @override
  void initState() {
    super.initState();
    _inputController = TextEditingController(text: '${widget.initialTarget}');
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Jump to Paragraph'),
      content: TextField(
        controller: _inputController,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: InputDecoration(
          labelText: 'Paragraph number (1 - ${widget.paragraphCount})',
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
            Navigator.of(
              context,
            ).pop(int.tryParse(_inputController.text.trim()));
          },
          child: const Text('Jump'),
        ),
      ],
    );
  }
}
