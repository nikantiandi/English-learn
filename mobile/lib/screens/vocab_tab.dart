// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';

class VocabTab extends StatefulWidget {
  const VocabTab({super.key});

  @override
  State<VocabTab> createState() => _VocabTabState();
}

class _VocabTabState extends State<VocabTab> {
  String _query = '';
  String _sourceFilter = 'all';
  bool _flashcardMode = false;
  int _cardIndex = 0;
  bool _revealed = false;

  String _srcLabel(String src) => switch (src) {
        'reading' => '阅读',
        'listening' => '精听',
        _ => src,
      };

  Future<void> _editNote(MobileSavedWord word) async {
    final ctrl = TextEditingController(text: word.note);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('编辑笔记 · ${word.lemma}'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: '个人记忆笔记',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<MobileAppState>().updateSavedWordNote(word, ctrl.text);
    }
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final palette = MobileAppPalette.of(context);
    final q = _query.trim().toLowerCase();

    final filtered = state.savedWords.where((w) {
      if (_sourceFilter != 'all' &&
          w.sourceType.toLowerCase() != _sourceFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return w.lemma.toLowerCase().contains(q) ||
          w.definition.toLowerCase().contains(q) ||
          w.sentence.toLowerCase().contains(q) ||
          w.note.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('生词本 (${filtered.length})'),
        actions: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('列表')),
              ButtonSegment(value: true, label: Text('闪卡')),
            ],
            selected: {_flashcardMode},
            onSelectionChanged: (sel) {
              setState(() {
                _flashcardMode = sel.first;
                _cardIndex = 0;
                _revealed = false;
              });
            },
          ),
          const SizedBox(width: 10),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: palette.cardBorder),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: TextField(
              onChanged: (v) => setState(() {
                _query = v;
                _cardIndex = 0;
                _revealed = false;
              }),
              decoration: const InputDecoration(
                hintText: '搜索生词、释义或例句…',
                prefixIcon: Icon(Icons.search, size: 20),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                for (final (key, label) in const [
                  ('all', '全部'),
                  ('reading', '阅读'),
                  ('listening', '精听'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: _sourceFilter == key,
                      label: Text(label),
                      onSelected: (_) => setState(() {
                        _sourceFilter = key;
                        _cardIndex = 0;
                        _revealed = false;
                      }),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        '暂无生词，在听力或阅读中点击英文单词即可查词并收藏。',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: palette.muted),
                      ),
                    ),
                  )
                : _flashcardMode
                    ? _buildFlashcardView(context, filtered)
                    : _buildListView(context, filtered),
          ),
        ],
      ),
    );
  }

  Widget _buildListView(BuildContext context, List<MobileSavedWord> words) {
    final palette = MobileAppPalette.of(context);
    final tts = context.read<MobileAppState>().tts;

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: words.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final w = words[index];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Text(
                            w.lemma,
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: palette.ink,
                            ),
                          ),
                          if (w.pronunciation.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                w.pronunciation,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: palette.greenDeep,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: '朗读单词',
                      onPressed: () => tts.speakWord(w.lemma),
                      icon: Icon(
                        Icons.volume_up_outlined,
                        size: 18,
                        color: palette.greenDeep,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.greenSoft,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: palette.greenBorder),
                      ),
                      child: Text(
                        _srcLabel(w.sourceType),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: palette.greenDeep,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: '编辑笔记',
                      onPressed: () => _editNote(w),
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: palette.inkSoft,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: '删除生词',
                      onPressed: () =>
                          context.read<MobileAppState>().deleteSavedWord(w.id),
                      icon: Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  w.contextMeaning.isNotEmpty ? w.contextMeaning : w.definition,
                  style: TextStyle(
                    fontSize: 14,
                    color: palette.ink,
                    height: 1.45,
                  ),
                ),
                if (w.sentence.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: palette.panelTint,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: palette.cardBorder),
                    ),
                    child: Text(
                      w.sentence,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: palette.muted,
                        fontStyle: FontStyle.italic,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
                if (w.note.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '笔记：${w.note}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: palette.greenDeep,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFlashcardView(
    BuildContext context,
    List<MobileSavedWord> words,
  ) {
    final safeIdx = _cardIndex.clamp(0, words.length - 1);
    final word = words[safeIdx];
    final palette = MobileAppPalette.of(context);
    final tts = context.read<MobileAppState>().tts;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        children: [
          Text(
            '${safeIdx + 1} / ${words.length}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.muted,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _revealed = !_revealed),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: palette.border),
                ),
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          word.lemma,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: palette.ink,
                          ),
                        ),
                        if (word.pronunciation.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            word.pronunciation,
                            style: TextStyle(
                              fontSize: 14.5,
                              color: palette.greenDeep,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => tts.speakWord(word.lemma),
                          icon: const Icon(Icons.volume_up_outlined, size: 17),
                          label: const Text('发音'),
                        ),
                        const SizedBox(height: 20),
                        if (!_revealed)
                          Text(
                            '点击卡片显示释义与语境',
                            style: TextStyle(color: palette.muted),
                          )
                        else ...[
                          Text(
                            word.contextMeaning.isNotEmpty
                                ? word.contextMeaning
                                : word.definition,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16.5,
                              color: palette.ink,
                              height: 1.5,
                            ),
                          ),
                          if (word.sentence.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: palette.highlight,
                                borderRadius: BorderRadius.circular(12),
                                border:
                                    Border.all(color: palette.highlightBorder),
                              ),
                              child: Text(
                                word.sentence,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: palette.inkSoft,
                                  fontStyle: FontStyle.italic,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                          if (word.note.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              '笔记：${word.note}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: palette.greenDeep,
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              OutlinedButton.icon(
                onPressed: safeIdx > 0
                    ? () => setState(() {
                          _cardIndex = safeIdx - 1;
                          _revealed = false;
                        })
                    : null,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('上一个'),
              ),
              FilledButton.icon(
                onPressed: safeIdx < words.length - 1
                    ? () => setState(() {
                          _cardIndex = safeIdx + 1;
                          _revealed = false;
                        })
                    : null,
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: const Text('下一个'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
