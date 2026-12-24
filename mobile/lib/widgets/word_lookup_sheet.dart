import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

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
  });

  final String rawWord;
  final String sourceType;
  final String sentence;
  final String sentenceTranslation;
  final String articleId;
  final String sourceId;
  final String sourceTitle;
  final int paragraphIndex;

  @override
  State<WordLookupSheet> createState() => _WordLookupSheetState();
}

class _WordLookupSheetState extends State<WordLookupSheet> {
  MobileDictionaryEntry? _entry;
  bool _loading = true;
  bool _saved = false;
  bool _showEnglishDef = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _lookup();
  }

  Future<void> _lookup() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final dict = context.read<MobileAppState>().dictionary;
    try {
      final result = await dict.lookup(widget.rawWord);
      if (!mounted) return;
      setState(() {
        _entry = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _saveToVocab() async {
    final state = context.read<MobileAppState>();
    final cleaned = widget.rawWord.replaceAll(RegExp(r"[^A-Za-z'-]"), '');
    final lemma =
        _entry?.lemma ?? (cleaned.isNotEmpty ? cleaned : widget.rawWord);
    final def = _entry?.definition ?? '（离线词典未收录，请补充笔记）';
    await state.saveWord(
      lemma: lemma,
      definition: def,
      pronunciation: _entry?.displayPhonetic ?? '',
      sentence: widget.sentence,
      sentenceTranslation: widget.sentenceTranslation,
      sourceType: widget.sourceType,
      articleId: widget.articleId,
      sourceId: widget.sourceId,
      sourceTitle: widget.sourceTitle,
      paragraphIndex: widget.paragraphIndex,
    );
    if (!mounted) return;
    setState(() => _saved = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已将 "$lemma" 加入生词本')),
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
    final displayWord = _entry?.lemma ?? widget.rawWord;
    final alreadyInVocab = _saved ||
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
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _saved ? null : _saveToVocab,
                        icon: Icon(
                          alreadyInVocab ? Icons.check : Icons.bookmark_add,
                          size: 18,
                        ),
                        label: Text(
                          _saved
                              ? '已收藏'
                              : alreadyInVocab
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
                      '离线词典未找到 "${widget.rawWord}"，仍可直接点击右上角加入生词本。',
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
                      Text(
                        '双语例句',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: palette.greenDeep,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final ex in _entry!.examples.take(3))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: palette.panelTint,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: palette.cardBorder),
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
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        ex.en,
                                        style:
                                            theme.textTheme.bodyMedium?.copyWith(
                                          color: palette.ink,
                                          height: 1.45,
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
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: palette.muted,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                  if (widget.sentence.isNotEmpty) ...[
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
                            widget.sentence,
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
                ],
              ),
            ),
    );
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
