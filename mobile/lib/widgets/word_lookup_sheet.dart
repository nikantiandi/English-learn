// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/mobile_offline_dictionary.dart';
import '../state/mobile_app_state.dart';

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

  @override
  void initState() {
    super.initState();
    _lookup();
  }

  Future<void> _lookup() async {
    final dict = context.read<MobileAppState>().dictionary;
    try {
      final result = await dict.lookup(widget.rawWord);
      if (!mounted) return;
      setState(() {
        _entry = result;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _saveToVocab() async {
    final state = context.read<MobileAppState>();
    final cleaned = widget.rawWord.replaceAll(RegExp(r"[^A-Za-z'-]"), '');
    final lemma = _entry?.lemma ?? (cleaned.isNotEmpty ? cleaned : widget.rawWord);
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: _loading
          ? const SizedBox(
              height: 140,
              child: Center(child: CircularProgressIndicator()),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _entry?.lemma ?? widget.rawWord,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (_entry != null &&
                                _entry!.displayPhonetic.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  _entry!.displayPhonetic,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _saved ? null : _saveToVocab,
                        icon: Icon(_saved ? Icons.check : Icons.bookmark_add),
                        label: Text(_saved ? '已收藏' : '加入生词本'),
                      ),
                    ],
                  ),
                  if (_entry != null && _entry!.examTags.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final tag in _entry!.examTags)
                          Chip(
                            label: Text(tag),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (_entry == null)
                    Text(
                      '离线词典未找到 "${widget.rawWord}"，仍可直接点击右上角加入生词本。',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    )
                  else ...[
                    Text(
                      _entry!.definition,
                      style: theme.textTheme.bodyLarge?.copyWith(height: 1.45),
                    ),
                    if (_entry!.wordForms.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        '词形：${_entry!.wordForms.join(' · ')}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (_entry!.examples.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        '例句',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: cs.primary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final ex in _entry!.examples.take(2))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest.withValues(
                                alpha: 0.5,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(ex.en, style: theme.textTheme.bodyMedium),
                                if (ex.zh != null && ex.zh!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Text(
                                      ex.zh!,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: cs.onSurfaceVariant,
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
                    const SizedBox(height: 8),
                    Text(
                      '语境原句：${widget.sentence}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
