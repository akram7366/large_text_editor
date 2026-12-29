import 'package:large_text_editor/large_text_editor.dart';
import 'package:material_ui/material_ui.dart';

enum _EditorKind { largeTextEditor, standardTextField }

/// Interactive side-by-side benchmark comparing [LargeTextEditor] against
/// Flutter's built-in multi-line [TextField] on large documents.
class EditorComparisonPage extends StatefulWidget {
  const EditorComparisonPage({super.key});

  @override
  State<EditorComparisonPage> createState() => _EditorComparisonPageState();
}

class _EditorComparisonPageState extends State<EditorComparisonPage>
    with SingleTickerProviderStateMixin {
  static const List<int> _kPresetCounts = <int>[1000, 5000, 15000, 50000];

  int _paragraphCount = 5000;
  _EditorKind _selectedEditor = _EditorKind.largeTextEditor;

  late String _sampleText;
  LargeTextEditorController? _largeController;
  TextEditingController? _standardController;
  final ScrollController _largeScrollController = ScrollController();
  final ScrollController _standardScrollController = ScrollController();

  int? _largeLoadMs;
  int? _standardLoadMs;
  bool _standardLoaded = false;

  late final AnimationController _smoothnessTicker;

  @override
  void initState() {
    super.initState();
    _smoothnessTicker = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _sampleText = _generateDocument(_paragraphCount);
    _loadLargeEditor();
  }

  @override
  void dispose() {
    _smoothnessTicker.dispose();
    _largeController?.dispose();
    _standardController?.dispose();
    _largeScrollController.dispose();
    _standardScrollController.dispose();
    super.dispose();
  }

  static const List<String> _kEnglishSamples = <String>[
    'Long-form writers, translators, and log inspectors routinely open files containing hundreds of thousands of words. Keeping only visible paragraphs mounted lets the editor open massive drafts instantaneously while preserving smooth 60fps scrolling.',
    'The evening express slowed across the iron bridge as warm cabin lights reflected off the dark river below. Inside the quiet third carriage, a novelist scrolled smoothly through five hundred pages of revisions without a single dropped frame.',
    'Standard Flutter TextField widgets lay out the entire document inside a single RenderParagraph. As text grows past a few thousand lines, layout, hit-testing, and every single keystroke become noticeably sluggish.',
    'By anchoring the viewport directly at the target position, jumping straight to the middle of a 50,000-paragraph draft happens instantly without measuring the tens of thousands of paragraphs above it.',
    'Even when mixing right-to-left Arabic prose with left-to-right technical notes, per-paragraph BiDi detection keeps alignment crisp and natural without rebuilding neighboring paragraphs.',
  ];

  static const List<String> _kArabicSamples = <String>[
    'عند تحرير الكتب والروايات والمقالات الطويلة، يتوقف الأداء السلس على بناء الفقرات الظاهرة على الشاشة فقط دون إرهاق الذاكرة أو تجميد واجهة المستخدم أثناء الكتابة والتمرير.',
    'تتجاور الفقرات العربية والإنجليزية في هذا المستند التجريبي لتختبر بنفسك سلاسة التمرير وسرعة فتح الملفات الضخمة مقارنةً بمربع النص التقليدي في Flutter.',
    'جرّب التمرير السريع أو الكتابة في منتصف المستند وراقب شريط سلاسة الواجهة في الأعلى لترى الفرق العملي المباشر في زمن الإطارات والاستجابة.',
  ];

  String _generateDocument(int count) {
    return List<String>.generate(count, (i) {
      final n = i + 1;
      final chapter = (i ~/ 25) + 1;
      final offsetInChapter = i % 25;

      if (offsetInChapter == 24) {
        return '';
      }
      if (offsetInChapter == 0) {
        return chapter.isEven
            ? 'الفصل $chapter — اختبار الأداء على المستندات الضخمة'
            : 'Chapter $chapter — Large Document Benchmark';
      }
      if (offsetInChapter % 3 == 0) {
        return '($n) ${_kArabicSamples[i % _kArabicSamples.length]}';
      }
      return '($n) ${_kEnglishSamples[i % _kEnglishSamples.length]}';
    }).join('\n');
  }

  void _selectCount(int count) {
    if (count == _paragraphCount) return;
    final previousStandard = _standardController;
    setState(() {
      _paragraphCount = count;
      _sampleText = _generateDocument(count);
      _standardController = null;
      _standardLoaded = false;
      _standardLoadMs = null;
    });
    if (previousStandard != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        previousStandard.dispose();
      });
    }
    _loadLargeEditor();
  }

  void _loadLargeEditor() {
    final sw = Stopwatch()..start();
    final previous = _largeController;
    final next = LargeTextEditorController(initialText: _sampleText);
    setState(() {
      _largeController = next;
      _largeLoadMs = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      previous?.dispose();
      if (!mounted || !identical(_largeController, next)) return;
      sw.stop();
      setState(() {
        _largeLoadMs = sw.elapsedMilliseconds;
      });
    });
  }

  void _loadStandardTextField() {
    final sw = Stopwatch()..start();
    final previous = _standardController;
    final next = TextEditingController(text: _sampleText);
    setState(() {
      _standardController = next;
      _standardLoaded = true;
      _standardLoadMs = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      previous?.dispose();
      if (!mounted || !identical(_standardController, next)) return;
      sw.stop();
      setState(() {
        _standardLoadMs = sw.elapsedMilliseconds;
      });
    });
  }

  void _unloadStandardTextField() {
    final previous = _standardController;
    setState(() {
      _standardController = null;
      _standardLoaded = false;
      _standardLoadMs = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      previous?.dispose();
    });
  }

  String _formatCount(int count) {
    if (count >= 1000) {
      return '${count ~/ 1000}k';
    }
    return '$count';
  }

  String _formatByteSize(String text) {
    final kb = text.length / 1024;
    if (kb >= 1024) {
      return '${(kb / 1024).toStringAsFixed(1)} MB';
    }
    return '${kb.round()} KB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mountedCount = _largeController?.mountedItems.length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('LargeTextEditor vs TextField'),
        actions: [
          if (_selectedEditor == _EditorKind.largeTextEditor &&
              _largeController != null)
            TextButton.icon(
              onPressed: () {
                _largeController!.jumpToParagraph(_paragraphCount ~/ 2);
              },
              icon: const Icon(Icons.my_location, size: 18),
              label: const Text('Jump middle'),
            ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Text('Document:', style: theme.textTheme.labelLarge),
                      const SizedBox(width: 8),
                      for (final count in _kPresetCounts) ...[
                        ChoiceChip(
                          label: Text('${_formatCount(count)} lines'),
                          selected: _paragraphCount == count,
                          onSelected: (_) => _selectCount(count),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        _formatByteSize(_sampleText),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<_EditorKind>(
                  segments: const <ButtonSegment<_EditorKind>>[
                    ButtonSegment<_EditorKind>(
                      value: _EditorKind.largeTextEditor,
                      icon: Icon(Icons.bolt),
                      label: Text('LargeTextEditor'),
                    ),
                    ButtonSegment<_EditorKind>(
                      value: _EditorKind.standardTextField,
                      icon: Icon(Icons.text_fields),
                      label: Text('Standard TextField'),
                    ),
                  ],
                  selected: <_EditorKind>{_selectedEditor},
                  onSelectionChanged: (selection) {
                    setState(() => _selectedEditor = selection.first);
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _MetricCard(
                        title: 'LargeTextEditor',
                        value: _largeLoadMs == null
                            ? 'Loading...'
                            : '$_largeLoadMs ms',
                        subtitle: 'Mounted: ~$mountedCount / $_paragraphCount',
                        highlighted:
                            _selectedEditor == _EditorKind.largeTextEditor,
                        accentColor: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MetricCard(
                        title: 'Standard TextField',
                        value: !_standardLoaded
                            ? 'Not loaded'
                            : (_standardLoadMs == null
                                  ? 'Laying out...'
                                  : '$_standardLoadMs ms'),
                        subtitle: _standardLoaded
                            ? 'Single RenderParagraph'
                            : 'Tap below to test',
                        highlighted:
                            _selectedEditor == _EditorKind.standardTextField,
                        accentColor: scheme.error,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      'UI thread smoothness:',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AnimatedBuilder(
                        animation: _smoothnessTicker,
                        builder: (context, _) {
                          return LinearProgressIndicator(
                            value: _smoothnessTicker.value,
                            minHeight: 4,
                            borderRadius: BorderRadius.circular(2),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _selectedEditor == _EditorKind.largeTextEditor
                ? _buildLargeEditor()
                : _buildStandardEditor(theme),
          ),
        ],
      ),
    );
  }

  Widget _buildLargeEditor() {
    final controller = _largeController;
    if (controller == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return LargeTextEditor(
      key: ObjectKey(controller),
      controller: controller,
      scrollController: _largeScrollController,
      autoDetectDirection: true,
      style: const TextStyle(fontSize: 16, height: 1.5),
      toolbarDisplayMode: LargeTextToolbarDisplayMode.iconsAndText,
      toolbarLabels: const LargeTextEditorLabels.english(),
    );
  }

  Widget _buildStandardEditor(ThemeData theme) {
    if (!_standardLoaded || _standardController == null) {
      final isHeavy = _paragraphCount >= 5000;
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isHeavy ? Icons.warning_amber_rounded : Icons.text_fields,
                      size: 40,
                      color: isHeavy
                          ? theme.colorScheme.error
                          : theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Load $_paragraphCount paragraphs in Flutter TextField?',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isHeavy
                          ? 'Standard TextField lays out the entire document in a single RenderParagraph. '
                                'With $_paragraphCount paragraphs, loading, scrolling, or typing may freeze the UI for several seconds.'
                          : 'Watch the smoothness bar above and load time when mounting all $_paragraphCount paragraphs at once.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _loadStandardTextField,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Load in Standard TextField'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Container(
          color: theme.colorScheme.errorContainer.withValues(alpha: 0.45),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Try scrolling or typing below and watch the smoothness bar above.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              TextButton(
                onPressed: _unloadStandardTextField,
                child: const Text('Unload'),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _standardScrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _standardController,
              maxLines: null,
              style: const TextStyle(fontSize: 16, height: 1.5),
              decoration: const InputDecoration.collapsed(
                hintText: 'Standard Flutter TextField...',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.highlighted,
    required this.accentColor,
  });

  final String title;
  final String value;
  final String subtitle;
  final bool highlighted;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: highlighted
            ? accentColor.withValues(alpha: 0.10)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlighted ? accentColor : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: highlighted
                  ? accentColor
                  : theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
