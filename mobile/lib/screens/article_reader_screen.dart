// ignore: deprecated_member_use
import 'package:flutter/gestures.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/mobile_app_state.dart';
import '../widgets/word_lookup_sheet.dart';

enum ReaderThemeMode { light, sepia, dark }

class ArticleReaderScreen extends StatefulWidget {
  const ArticleReaderScreen({super.key, required this.article});

  final MobileReadingArticle article;

  @override
  State<ArticleReaderScreen> createState() => _ArticleReaderScreenState();
}

class _ArticleReaderScreenState extends State<ArticleReaderScreen> {
  final _scrollCtrl = ScrollController();
  ReaderThemeMode _themeMode = ReaderThemeMode.light;
  double _fontSize = 17.5;
  List<MobileReadingAnnotation> _annotations = const [];
  List<MobileAiCacheEntry> _aiCache = const [];
  double _scrollPercent = 0.0;

  @override
  void initState() {
    super.initState();
    _loadExtras();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadExtras() async {
    final store = context.read<MobileAppState>().store;
    if (store == null) return;
    final anns = await store.listAnnotations(widget.article.id);
    final ai = await store.listAiCacheForArticle(widget.article.id);
    final prog = await store.getProgress(widget.article.id);
    if (!mounted) return;
    setState(() {
      _annotations = anns;
      _aiCache = ai;
      _scrollPercent = prog?.percent ?? 0.0;
    });
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final max = _scrollCtrl.position.maxScrollExtent;
    if (max <= 0) return;
    final pct = (_scrollCtrl.offset / max).clamp(0.0, 1.0);
    if ((pct - _scrollPercent).abs() >= 0.05) {
      setState(() => _scrollPercent = pct);
      final totalParas = widget.article.paragraphs.length;
      final pIdx = totalParas > 0 ? (pct * (totalParas - 1)).round() : 0;
      context.read<MobileAppState>().updateReadingProgress(
            articleId: widget.article.id,
            paragraphIndex: pIdx,
            percent: pct,
          );
    }
  }

  Color get _bgColor => switch (_themeMode) {
        ReaderThemeMode.light => const Color(0xFFFFFFFF),
        ReaderThemeMode.sepia => const Color(0xFFF6EFE0),
        ReaderThemeMode.dark => const Color(0xFF16191D),
      };

  Color get _fgColor => switch (_themeMode) {
        ReaderThemeMode.light => const Color(0xFF1A1E24),
        ReaderThemeMode.sepia => const Color(0xFF3A2E1E),
        ReaderThemeMode.dark => const Color(0xFFE6E9EF),
      };

  Future<void> _openDisplaySettings() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('阅读主题', style: Theme.of(ctx).textTheme.titleSmall),
              const SizedBox(height: 10),
              SegmentedButton<ReaderThemeMode>(
                segments: const [
                  ButtonSegment(value: ReaderThemeMode.light, label: Text('浅色')),
                  ButtonSegment(value: ReaderThemeMode.sepia, label: Text('护眼')),
                  ButtonSegment(value: ReaderThemeMode.dark, label: Text('深色')),
                ],
                selected: {_themeMode},
                onSelectionChanged: (sel) {
                  setState(() => _themeMode = sel.first);
                  setSheetState(() {});
                },
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Text('字号 ${_fontSize.round()}',
                      style: Theme.of(ctx).textTheme.titleSmall),
                  Expanded(
                    child: Slider(
                      min: 14,
                      max: 24,
                      divisions: 10,
                      value: _fontSize,
                      onChanged: (v) {
                        setState(() => _fontSize = v);
                        setSheetState(() {});
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openParagraphNoteDialog(int pIndex, String paragraph) async {
    final noteCtrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('为第 ${pIndex + 1} 段添加高亮与笔记'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              paragraph.length > 120
                  ? '${paragraph.substring(0, 120)}…'
                  : paragraph,
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: '笔记 / 句意理解',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存标注'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      await context.read<MobileAppState>().addAnnotation(
            articleId: widget.article.id,
            paragraphIndex: pIndex,
            selectedText: paragraph.length > 160
                ? paragraph.substring(0, 160)
                : paragraph,
            note: noteCtrl.text,
          );
      await _loadExtras();
    }
    noteCtrl.dispose();
  }

  Future<void> _openAiNotesSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: SizedBox(
          height: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('电脑端同步的 AI 精读笔记',
                  style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 12),
              Expanded(
                child: _aiCache.isEmpty
                    ? const Center(child: Text('暂无已同步的 AI 解析缓存'))
                    : ListView.separated(
                        itemCount: _aiCache.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (_, i) {
                          final item = _aiCache[i];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.kind.isEmpty ? 'AI 解析' : item.kind,
                                style: Theme.of(ctx).textTheme.labelLarge,
                              ),
                              const SizedBox(height: 4),
                              SelectableText(item.content),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除文章'),
        content: const Text('确定删除这篇文章吗？删除操作会同步到云端与电脑端。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<MobileAppState>().deleteArticle(widget.article.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final prog = state.readingProgress[widget.article.id];
    final paragraphs = widget.article.paragraphs;
    final annsByPara = <int, List<MobileReadingAnnotation>>{};
    for (final ann in _annotations) {
      annsByPara.putIfAbsent(ann.paragraphIndex, () => []).add(ann);
    }

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _bgColor,
        foregroundColor: _fgColor,
        elevation: 0,
        title: Text(
          widget.article.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_aiCache.isNotEmpty)
            IconButton(
              tooltip: 'AI 笔记',
              onPressed: _openAiNotesSheet,
              icon: const Icon(Icons.auto_awesome_outlined),
            ),
          IconButton(
            tooltip: '排版与护眼主题',
            onPressed: _openDisplaySettings,
            icon: const Icon(Icons.text_fields),
          ),
          IconButton(
            tooltip: '删除文章',
            onPressed: _confirmDelete,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              itemCount: paragraphs.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.article.title,
                          style: TextStyle(
                            color: _fgColor,
                            fontSize: _fontSize + 5,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${widget.article.wordCount} 词 · 点击任意单词离线查词 · 长按段落添加笔记',
                          style: TextStyle(
                            color: _fgColor.withValues(alpha: 0.6),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  );
                }
                final pIdx = index - 1;
                final para = paragraphs[pIdx];
                final paraAnns = annsByPara[pIdx] ?? const [];
                return GestureDetector(
                  onLongPress: () => _openParagraphNoteDialog(pIdx, para),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: paraAnns.isNotEmpty
                        ? const EdgeInsets.all(10)
                        : EdgeInsets.zero,
                    decoration: paraAnns.isNotEmpty
                        ? BoxDecoration(
                            color: Colors.amber.withValues(
                              alpha: _themeMode == ReaderThemeMode.dark
                                  ? 0.14
                                  : 0.22,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          )
                        : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ReaderWordText(
                          text: para,
                          style: TextStyle(
                            color: _fgColor,
                            fontSize: _fontSize,
                            height: 1.65,
                          ),
                          onWordTap: (word) {
                            showWordLookupSheet(
                              context: context,
                              word: word,
                              sourceType: 'reading',
                              sentence: para,
                              articleId: widget.article.id,
                              sourceTitle: widget.article.title,
                              paragraphIndex: pIdx,
                            );
                          },
                        ),
                        for (final ann in paraAnns)
                          if (ann.note.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.edit_note,
                                    size: 16,
                                    color: _fgColor.withValues(alpha: 0.75),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      ann.note,
                                      style: TextStyle(
                                        color: _fgColor.withValues(alpha: 0.8),
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: _bgColor,
                border: Border(
                  top: BorderSide(color: _fgColor.withValues(alpha: 0.12)),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          prog?.isCompleted == true
                              ? '已完成阅读'
                              : '阅读进度 ${(_scrollPercent * 100).round()}%',
                          style: TextStyle(
                            color: _fgColor.withValues(alpha: 0.75),
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: prog?.isCompleted == true
                              ? 1.0
                              : _scrollPercent,
                          minHeight: 4,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.tonalIcon(
                    onPressed: prog?.isCompleted == true
                        ? null
                        : () async {
                            await context
                                .read<MobileAppState>()
                                .updateReadingProgress(
                                  articleId: widget.article.id,
                                  paragraphIndex:
                                      paragraphs.isEmpty ? 0 : paragraphs.length - 1,
                                  percent: 1.0,
                                  markCompleted: true,
                                );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('已标记为读完')),
                              );
                            }
                          },
                    icon: Icon(
                      prog?.isCompleted == true
                          ? Icons.check_circle
                          : Icons.done_all,
                    ),
                    label: Text(prog?.isCompleted == true ? '已读完' : '标记已读'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReaderWordText extends StatefulWidget {
  const _ReaderWordText({
    required this.text,
    required this.style,
    required this.onWordTap,
  });

  final String text;
  final TextStyle style;
  final void Function(String word) onWordTap;

  @override
  State<_ReaderWordText> createState() => _ReaderWordTextState();
}

class _ReaderWordTextState extends State<_ReaderWordText> {
  static final _tokenRegex = RegExp(r"([A-Za-z]+(?:['-][A-Za-z]+)*)|([^A-Za-z]+)");
  final List<TapGestureRecognizer> _recognizers = [];
  List<InlineSpan> _spans = const [];

  @override
  void initState() {
    super.initState();
    _rebuildSpans();
  }

  @override
  void didUpdateWidget(covariant _ReaderWordText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _rebuildSpans();
    }
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  void _rebuildSpans() {
    _disposeRecognizers();
    final spans = <InlineSpan>[];
    for (final match in _tokenRegex.allMatches(widget.text)) {
      final word = match.group(1);
      final other = match.group(2);
      if (word != null) {
        final recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onWordTap(word);
        _recognizers.add(recognizer);
        spans.add(TextSpan(text: word, recognizer: recognizer));
      } else if (other != null) {
        spans.add(TextSpan(text: other));
      }
    }
    _spans = spans;
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(TextSpan(style: widget.style, children: _spans));
  }
}
