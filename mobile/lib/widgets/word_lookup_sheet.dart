import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/mobile_offline_dictionary.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';

Future<void> showWordLookupSheet({
  required BuildContext context,
  required String word,
  required String sourceType,
  String sentence = '',
  String sentenceTranslation = '',
  String articleId = '',
  String sourceId = '',
  String sourceTitle = '',
  int paragraphIndex = 0,
  MobileSavedWord? existingSavedWord,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => WordLookupSheet(
      rawWord: word,
      sourceType: sourceType,
      sentence: sentence,
      sentenceTranslation: sentenceTranslation,
      articleId: articleId,
      sourceId: sourceId,
      sourceTitle: sourceTitle,
      paragraphIndex: paragraphIndex,
      existingSavedWord: existingSavedWord,
    ),
  );
}

class WordLookupSheet extends StatefulWidget {
  const WordLookupSheet({
    super.key,
    required this.rawWord,
    required this.sourceType,
    this.sentence = '',
    this.sentenceTranslation = '',
    this.articleId = '',
    this.sourceId = '',
    this.sourceTitle = '',
    this.paragraphIndex = 0,
    this.existingSavedWord,
  });

  final String rawWord;
  final String sourceType;
  final String sentence;
  final String sentenceTranslation;
  final String articleId;
  final String sourceId;
  final String sourceTitle;
  final int paragraphIndex;
  final MobileSavedWord? existingSavedWord;

  @override
  State<WordLookupSheet> createState() => _WordLookupSheetState();
}

class _LookupFrame {
  const _LookupFrame({
    required this.rawWord,
    required this.sentence,
    required this.sentenceTranslation,
    required this.sourceType,
    required this.articleId,
    required this.sourceId,
    required this.sourceTitle,
    required this.paragraphIndex,
    this.existingSavedWord,
  });

  final String rawWord;
  final String sentence;
  final String sentenceTranslation;
  final String sourceType;
  final String articleId;
  final String sourceId;
  final String sourceTitle;
  final int paragraphIndex;
  final MobileSavedWord? existingSavedWord;
}

class _WordLookupSheetState extends State<WordLookupSheet> {
  final List<_LookupFrame> _history = [];
  late _LookupFrame _current;

  final _contextMeaningCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  MobileDictionaryEntry? _entry;
  MobileSavedWord? _matchedSaved;
  bool _loading = true;
  bool _saving = false;
  bool _showEnglishDef = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _current = _LookupFrame(
      rawWord: widget.rawWord,
      sentence: widget.sentence,
      sentenceTranslation: widget.sentenceTranslation,
      sourceType: widget.sourceType,
      articleId: widget.articleId,
      sourceId: widget.sourceId,
      sourceTitle: widget.sourceTitle,
      paragraphIndex: widget.paragraphIndex,
      existingSavedWord: widget.existingSavedWord,
    );
    _lookup();
  }

  @override
  void dispose() {
    _contextMeaningCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  String _resolvedLemma(MobileDictionaryEntry? entry) {
    final cleaned = _current.rawWord.replaceAll(RegExp(r"[^A-Za-z'-]"), '');
    return entry?.lemma ??
        (cleaned.isNotEmpty ? cleaned : _current.rawWord.trim());
  }

  void _syncMatchedSaved(MobileAppState state, MobileDictionaryEntry? entry) {
    final lemma = _resolvedLemma(entry);
    final found = _current.existingSavedWord != null &&
            state.savedWords.any((w) => w.id == _current.existingSavedWord!.id)
        ? state.savedWords
            .firstWhere((w) => w.id == _current.existingSavedWord!.id)
        : state.findExistingSavedWord(
            lemma: lemma,
            sentence: _current.sentence,
          );
    _matchedSaved = found;
    _contextMeaningCtrl.text = found?.contextMeaning ?? '';
    _noteCtrl.text = found?.note ?? '';
  }

  Future<void> _lookup() async {
    setState(() {
      _loading = true;
      _error = null;
      _showEnglishDef = false;
    });
    final state = context.read<MobileAppState>();
    final dict = state.dictionary;
    try {
      final result = await dict.lookup(_current.rawWord);
      if (!mounted) return;
      _syncMatchedSaved(state, result);
      final displayWord = _resolvedLemma(result);
      state.recordLookupHistory(displayWord);
      setState(() {
        _entry = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      _syncMatchedSaved(state, null);
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  void _pushChainedLookup(String word, String exampleSentence, String? exampleZh) {
    final cleaned = word.trim();
    if (cleaned.isEmpty) return;
    _history.add(_current);
    _current = _LookupFrame(
      rawWord: cleaned,
      sentence: exampleSentence,
      sentenceTranslation: exampleZh ?? '',
      sourceType: 'manual',
      articleId: '',
      sourceId: '',
      sourceTitle: '例句链式查词',
      paragraphIndex: 0,
    );
    _lookup();
  }

  void _popHistory() {
    if (_history.isEmpty) return;
    _current = _history.removeLast();
    _lookup();
  }

  Future<void> _saveToVocab() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final state = context.read<MobileAppState>();
      final lemma = _resolvedLemma(_entry);
      final def = _entry?.definition ??
          (_matchedSaved?.definition.isNotEmpty == true
              ? _matchedSaved!.definition
              : '（离线词典未收录，请补充笔记）');
      final wasExisting = _matchedSaved != null;
      final saved = await state.saveWord(
        lemma: lemma,
        definition: def,
        pronunciation:
            _entry?.displayPhonetic ?? _matchedSaved?.pronunciation ?? '',
        contextMeaning: _contextMeaningCtrl.text,
        note: _noteCtrl.text,
        sentence: _current.sentence,
        sentenceTranslation: _current.sentenceTranslation,
        sourceType: _current.sourceType,
        articleId: _current.articleId,
        sourceId: _current.sourceId,
        sourceTitle: _current.sourceTitle,
        paragraphIndex: _current.paragraphIndex,
        existingId: _matchedSaved?.id,
      );
      if (!mounted) return;
      setState(() {
        _matchedSaved = saved;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            wasExisting ? '已更新生词 "$lemma"' : '已将 "$lemma" 加入生词本',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败：$e')),
        );
      }
    }
  }

  Future<void> _unsaveWord() async {
    final existing = _matchedSaved;
    if (existing == null || _saving) return;
    setState(() => _saving = true);
    try {
      await context.read<MobileAppState>().deleteSavedWord(existing.id);
      if (!mounted) return;
      setState(() {
        _matchedSaved = null;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已将 "${existing.lemma}" 移出生词本')),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('操作失败：$e')),
        );
      }
    }
  }

  Future<void> _copyDefinition() async {
    final word = _resolvedLemma(_entry);
    final phonetic = _entry?.displayPhonetic ?? '';
    final def = _entry?.definition ?? _matchedSaved?.definition ?? '';
    final buf = StringBuffer(word);
    if (phonetic.isNotEmpty) buf.write('  $phonetic');
    if (def.isNotEmpty) {
      buf.write('\n${def.replaceAll(r'\n', '\n')}');
    }
    await Clipboard.setData(ClipboardData(text: buf.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        duration: Duration(milliseconds: 1400),
        content: Text('已复制词条释义'),
      ),
    );
  }

  List<String> _splitDefinitionLines(String raw) {
    return raw
        .replaceAll(r'\n', '\n')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = MobileAppPalette.of(context);
    final state = context.watch<MobileAppState>();
    final displayWord = _resolvedLemma(_entry);
    final hasThisContextSaved = _matchedSaved != null;
    final hasAnyLemmaSaved =
        hasThisContextSaved ||
        state.savedWordLemmas.contains(displayWord.trim().toLowerCase());

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: _loading
          ? ValueListenableBuilder<DictionaryInitState>(
              valueListenable: state.dictionary.statusListenable,
              builder: (context, dictStatus, _) {
                final hint = dictStatus == DictionaryInitState.extracting
                    ? '首次启动正在解压离线词典（约需 1-3 秒）…'
                    : '正在查询离线词典…';
                return SizedBox(
                  height: 150,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 12),
                        Text(
                          hint,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_history.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ActionChip(
                        avatar: Icon(
                          Icons.arrow_back,
                          size: 16,
                          color: palette.greenDeep,
                        ),
                        label: Text('返回 ${_history.last.rawWord}'),
                        onPressed: _popHistory,
                      ),
                    ),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayWord,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: palette.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (_entry != null &&
                                    _entry!.displayPhonetic.isNotEmpty)
                                  Text(
                                    _entry!.displayPhonetic,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: palette.greenDeep,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                _SpeakPillButton(
                                  label: '美音',
                                  palette: palette,
                                  onTap: () => state.tts
                                      .speakWord(displayWord, uk: false),
                                ),
                                _SpeakPillButton(
                                  label: '英音',
                                  palette: palette,
                                  onTap: () => state.tts
                                      .speakWord(displayWord, uk: true),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        tooltip: '复制释义',
                        onPressed: _copyDefinition,
                        icon: Icon(
                          Icons.copy_outlined,
                          size: 20,
                          color: palette.inkSoft,
                        ),
                      ),
                      if (hasThisContextSaved)
                        IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          tooltip: '移出生词本',
                          onPressed: _saving ? null : _unsaveWord,
                          icon: Icon(
                            Icons.bookmark_remove_outlined,
                            size: 22,
                            color: palette.danger,
                          ),
                        ),
                      FilledButton.icon(
                        onPressed: _saving ? null : _saveToVocab,
                        icon: Icon(
                          hasThisContextSaved
                              ? Icons.save_outlined
                              : hasAnyLemmaSaved
                                  ? Icons.bookmark_added_outlined
                                  : Icons.bookmark_add,
                          size: 18,
                        ),
                        label: Text(
                          hasThisContextSaved
                              ? '更新生词'
                              : hasAnyLemmaSaved
                                  ? '再存语境'
                                  : '加入生词本',
                        ),
                      ),
                    ],
                  ),
                  if (_entry != null &&
                      (_entry!.examTags.isNotEmpty ||
                          _entry!.collinsStars > 0 ||
                          _entry!.isOxford3000)) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final tag in _entry!.examTags)
                          _MetaBadge(
                            label: tag,
                            bg: palette.greenSoft,
                            border: palette.greenBorder,
                            fg: palette.greenDeep,
                          ),
                        if (_entry!.isOxford3000)
                          _MetaBadge(
                            label: 'Oxford 3000',
                            bg: palette.highlight,
                            border: palette.highlightBorder,
                            fg: palette.starActive,
                          ),
                        if (_entry!.collinsStars > 0)
                          _MetaBadge(
                            label: '柯林斯 ${'★' * _entry!.collinsStars}',
                            bg: palette.highlight,
                            border: palette.highlightBorder,
                            fg: palette.starActive,
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (_error != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: palette.dangerSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: palette.dangerBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '离线词典初始化失败',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: palette.danger,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _error!,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: palette.inkSoft,
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _lookup,
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('重试加载词典'),
                          ),
                        ],
                      ),
                    ),
                  ] else if (_entry == null)
                    Text(
                      '离线词典未找到 "${_current.rawWord}"，仍可直接点击右上角加入生词本。',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.muted,
                      ),
                    )
                  else ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: palette.panelTint,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: palette.cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final line in _splitDefinitionLines(
                            _entry!.definition,
                          ))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                line,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  height: 1.5,
                                  color: palette.ink,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_entry!.englishDefinition != null &&
                        _entry!.englishDefinition!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () =>
                            setState(() => _showEnglishDef = !_showEnglishDef),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            widthFactor: 1.0,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '英英释义',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: palette.greenDeep,
                                  ),
                                ),
                                Icon(
                                  _showEnglishDef
                                      ? Icons.expand_less
                                      : Icons.expand_more,
                                  size: 18,
                                  color: palette.greenDeep,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (_showEnglishDef)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            _entry!.englishDefinition!.replaceAll(r'\n', '\n'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.inkSoft,
                              height: 1.45,
                            ),
                          ),
                        ),
                    ],
                    if (_entry!.wordForms.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final form in _entry!.wordForms)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: palette.panelTint,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: palette.cardBorder),
                              ),
                              child: Text(
                                form,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.inkSoft,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (_entry!.examples.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Text(
                            '双语例句',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: palette.greenDeep,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '· 点击例句单词可继续查词',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (var i = 0; i < _entry!.examples.take(3).length; i++)
                        Builder(
                          builder: (_) {
                            final ex = _entry!.examples[i];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: palette.panelTint,
                                  borderRadius: BorderRadius.circular(12),
                                  border:
                                      Border.all(color: palette.cardBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (ex.senseLabel.isNotEmpty) ...[
                                      Text(
                                        ex.senseLabel,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: palette.greenDeep,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                    ],
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: _ChainedExampleText(
                                            key: ValueKey('lookup_example_$i'),
                                            text: ex.en,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                              color: palette.ink,
                                              height: 1.45,
                                            ),
                                            onWordTap: (w) =>
                                                _pushChainedLookup(
                                              w,
                                              ex.en,
                                              ex.zh,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          constraints: const BoxConstraints(
                                            minWidth: 48,
                                            minHeight: 48,
                                          ),
                                          tooltip: '朗读例句',
                                          onPressed: () =>
                                              state.tts.speak(ex.en, rate: 0.95),
                                          icon: Icon(
                                            Icons.volume_up_outlined,
                                            size: 20,
                                            color: palette.greenDeep,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (ex.zh != null && ex.zh!.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: Text(
                                          ex.zh!,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: palette.muted,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ],
                  if (_current.sentence.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: palette.highlight,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: palette.highlightBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '语境原句',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: palette.starActive,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _current.sentence,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.inkSoft,
                              fontStyle: FontStyle.italic,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    '语境释义与个人笔记',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: palette.greenDeep,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const ValueKey('lookup_context_meaning_field'),
                    controller: _contextMeaningCtrl,
                    decoration: const InputDecoration(
                      labelText: '语境释义（可选）',
                      hintText: '结合当前句意补充更贴切的中文含义',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const ValueKey('lookup_note_field'),
                    controller: _noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: '个人记忆笔记（可选）',
                      hintText: '词根词缀、近义词或易错点…',
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _ChainedExampleText extends StatefulWidget {
  const _ChainedExampleText({
    super.key,
    required this.text,
    required this.onWordTap,
    this.style,
  });

  final String text;
  final TextStyle? style;
  final ValueChanged<String> onWordTap;

  @override
  State<_ChainedExampleText> createState() => _ChainedExampleTextState();
}

class _ChainedExampleTextState extends State<_ChainedExampleText> {
  static final _tokenRegex =
      RegExp(r"([A-Za-z]+(?:['’-][A-Za-z]+)*)|([^A-Za-z]+)");
  final List<TapGestureRecognizer> _recognizers = [];
  List<InlineSpan> _spans = const [];

  @override
  void initState() {
    super.initState();
    _rebuild();
  }

  @override
  void didUpdateWidget(covariant _ChainedExampleText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _rebuild();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  void _rebuild() {
    _disposeRecognizers();
    final spans = <InlineSpan>[];
    for (final match in _tokenRegex.allMatches(widget.text)) {
      final word = match.group(1);
      final other = match.group(2);
      if (word != null) {
        final rec = TapGestureRecognizer()..onTap = () => widget.onWordTap(word);
        _recognizers.add(rec);
        spans.add(TextSpan(text: word, recognizer: rec));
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

class _SpeakPillButton extends StatelessWidget {
  const _SpeakPillButton({
    required this.label,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final MobileAppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '朗读$label',
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            widthFactor: 1.0,
            heightFactor: 1.0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: palette.greenSoft,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: palette.greenBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.volume_up_outlined,
                    size: 14,
                    color: palette.greenDeep,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: palette.greenDeep,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({
    required this.label,
    required this.bg,
    required this.border,
    required this.fg,
  });

  final String label;
  final Color bg;
  final Color border;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}
