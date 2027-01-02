import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import '../widgets/mascot_art.dart';

class WrongBookScreen extends StatefulWidget {
  const WrongBookScreen({super.key});

  @override
  State<WrongBookScreen> createState() => _WrongBookScreenState();
}

class _WrongBookScreenState extends State<WrongBookScreen> {
  String _statusFilter = 'active';
  String _examFilter = 'all';
  bool _loading = true;
  String? _error;
  WrongBookResponse? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final resp = await context.read<MobileAppState>().fetchWrongBook(
            status: _statusFilter,
            examType: _examFilter,
          );
      if (!mounted) return;
      setState(() {
        _data = resp;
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

  String _sectionLabel(String raw) => switch (raw.toLowerCase()) {
        'cloze' => '完形填空',
        'reading_a' || 'reading' => '阅读理解',
        'reading_b' || 'new_type' || 'partb' || 'part_b' => '新题型',
        'translation' => '翻译',
        'writing_a' || 'writinga' => '小作文',
        'writing_b' || 'writingb' => '大作文',
        _ => raw.isEmpty ? '真题' : raw,
      };

  String _examLabel(String raw) => switch (raw.toLowerCase()) {
        'english1' || 'english_1' || 'eng1' || 'en1' => '英语一',
        'english2' || 'english_2' || 'eng2' || 'en2' => '英语二',
        _ => raw.isEmpty ? '真题' : raw,
      };

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    final items = _data?.items ?? const <WrongBookItem>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('真题错题本'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : _load,
            icon: Icon(Icons.refresh, color: palette.inkSoft),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: palette.cardBorder),
        ),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                for (final (key, label) in const [
                  ('active', '待复习'),
                  ('mastered', '已掌握'),
                  ('all', '全部'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      selected: _statusFilter == key,
                      label: Text(label),
                      onSelected: (_) {
                        if (_statusFilter == key) return;
                        setState(() => _statusFilter = key);
                        _load();
                      },
                    ),
                  ),
                Container(
                  width: 1,
                  height: 18,
                  margin: const EdgeInsets.only(right: 8),
                  color: palette.border,
                ),
                for (final (key, label) in const [
                  ('all', '全部卷种'),
                  ('english1', '英语一'),
                  ('english2', '英语二'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: _examFilter == key,
                      label: Text(label),
                      onSelected: (_) {
                        if (_examFilter == key) return;
                        setState(() => _examFilter = key);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          if (_data != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '共 ${_data!.totalCount} 题 · 待复习 ${_data!.activeCount} 题（由电脑端备份同步）',
                  style: TextStyle(fontSize: 12, color: palette.muted),
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.cloud_off_outlined,
                                size: 42,
                                color: palette.danger,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: palette.inkSoft),
                              ),
                              const SizedBox(height: 14),
                              FilledButton(
                                onPressed: _load,
                                child: const Text('重试'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: items.isEmpty
                            ? ListView(
                                padding: const EdgeInsets.all(24),
                                children: [
                                  const SizedBox(height: 44),
                                  const Center(
                                    child: MascotCatSticker(size: 76),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    '暂无匹配的错题记录',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '在电脑端完成真题练习并上传云端备份后，可在此随时回顾错题与 AI 解析。',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: palette.muted,
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              )
                            : ListView.separated(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 6, 16, 24),
                                itemCount: items.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, idx) {
                                  final item = items[idx];
                                  return _WrongBookCard(
                                    item: item,
                                    examLabel: _examLabel(item.examType),
                                    sectionLabel:
                                        _sectionLabel(item.sectionKind),
                                  );
                                },
                              ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _WrongBookCard extends StatelessWidget {
  const _WrongBookCard({
    required this.item,
    required this.examLabel,
    required this.sectionLabel,
  });

  final WrongBookItem item;
  final String examLabel;
  final String sectionLabel;

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    final isActive = item.status == 'active';
    final titleParts = [
      if (item.year != null) '${item.year}',
      examLabel,
      sectionLabel,
      if (item.questionNumber != null) '第 ${item.questionNumber} 题',
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: isActive ? palette.highlight : palette.greenSoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isActive
                          ? palette.highlightBorder
                          : palette.greenBorder,
                    ),
                  ),
                  child: Text(
                    isActive ? '错 ${item.wrongCount} 次' : '已掌握',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isActive ? palette.starActive : palette.greenDeep,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    titleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: palette.ink,
                    ),
                  ),
                ),
              ],
            ),
            if (item.lastWrongAnswer.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '上次错选：${item.lastWrongAnswer.trim()}',
                style: TextStyle(fontSize: 13, color: palette.danger),
              ),
            ],
            if (item.userNote.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.panelTint,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.cardBorder),
                ),
                child: Text(
                  '笔记：${item.userNote.trim()}',
                  style: TextStyle(
                    fontSize: 12.8,
                    color: palette.inkSoft,
                    height: 1.45,
                  ),
                ),
              ),
            ],
            if (item.explanations.isNotEmpty) ...[
              const SizedBox(height: 8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 4),
                title: Text(
                  '查看 AI 解析（${item.explanations.length}）',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.greenDeep,
                  ),
                ),
                children: [
                  for (final exp in item.explanations)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.panelTint,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (exp.modelName.trim().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                exp.modelName.trim(),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: palette.muted,
                                ),
                              ),
                            ),
                          Text(
                            exp.contentMarkdown.trim(),
                            style: TextStyle(
                              fontSize: 12.8,
                              color: palette.ink,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
