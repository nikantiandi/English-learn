import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../podcast/podcast_models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';

class EpisodePickerSelection {
  const EpisodePickerSelection({
    required this.item,
    required this.regenerate,
    this.existingEpisode,
  });

  final ProbeEpisodeItem item;
  final bool regenerate;
  final Episode? existingEpisode;
}

Future<EpisodePickerSelection?> showEpisodePickerDialog(
  BuildContext context, {
  required ProbeEpisodesResult result,
  required AppState app,
}) {
  return showDialog<EpisodePickerSelection>(
    context: context,
    barrierColor: AppColors.dialogBarrier,
    builder: (_) => _EpisodePickerDialog(result: result, app: app),
  );
}

class _EpisodePickerDialog extends StatefulWidget {
  const _EpisodePickerDialog({required this.result, required this.app});

  final ProbeEpisodesResult result;
  final AppState app;

  @override
  State<_EpisodePickerDialog> createState() => _EpisodePickerDialogState();
}

class _EpisodePickerDialogState extends State<_EpisodePickerDialog> {
  final TextEditingController _filterController = TextEditingController();
  late ProbeEpisodeItem _selected;

  @override
  void initState() {
    super.initState();
    final episodes = widget.result.episodes;
    _selected = episodes.firstWhere(
      (ep) => ep.index == widget.result.defaultIndex,
      orElse: () => episodes.first,
    );
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  Episode? _existingFor(ProbeEpisodeItem item) {
    return widget.app.findGeneratedEpisode(
      sourceUrl: item.isDirectAudio ? item.audioUrl : item.url,
      sourceGuid: item.guid,
      page: item.isDirectAudio ? null : item.page,
    );
  }

  Future<void> _confirmRegenerate(Episode? existing) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.panel,
        title: const Text('重新生成这一集？'),
        content: const Text('这一集已经生成过。重新生成会复用已有下载与转写缓存，但可能覆盖当前输出目录中的精听材料。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认重新生成'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    Navigator.of(context).pop(
      EpisodePickerSelection(
        item: _selected,
        regenerate: true,
        existingEpisode: existing,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _filterController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.result.episodes
        : widget.result.episodes
              .where(
                (ep) =>
                    ep.title.toLowerCase().contains(query) ||
                    '${ep.index}'.contains(query),
              )
              .toList(growable: false);
    final selectedExisting = _existingFor(_selected);

    return Dialog(
      backgroundColor: AppColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 580),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.playlist_play_rounded,
                    size: 20,
                    color: AppColors.greenDeep,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '选择要生成的分集',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 17),
                    color: AppColors.muted,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (widget.result.title.isNotEmpty) widget.result.title,
                  '共 ${widget.result.episodes.length} 集，请选择要生成哪一集',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
              const SizedBox(height: 12),
              Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: AppColors.panelTint,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Icon(Icons.search, size: 15, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('episode-picker-filter'),
                        controller: _filterController,
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.ink,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: '按集号或标题关键词筛选…',
                          hintStyle: TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                    if (query.isNotEmpty)
                      InkWell(
                        onTap: () {
                          _filterController.clear();
                          setState(() {});
                        },
                        child: Icon(
                          Icons.close,
                          size: 14,
                          color: AppColors.muted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            '没有匹配的分集',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final isSelected = item.index == _selected.index;
                          final existing = _existingFor(item);
                          return Material(
                            color: isSelected
                                ? AppColors.greenSoft
                                : AppColors.panel,
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => setState(() => _selected = item),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppColors.greenBorder
                                        : AppColors.cardBorder,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? AppColors.panel
                                            : AppColors.panelTint,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: AppColors.cardBorder,
                                        ),
                                      ),
                                      child: Text(
                                        '第 ${item.index} 集',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: isSelected
                                              ? AppColors.greenDeep
                                              : AppColors.inkSoft,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        item.title.isNotEmpty
                                            ? item.title
                                            : '第 ${item.index} 集',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                    ),
                                    if (existing != null) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.greenSoft,
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                        ),
                                        child: Text(
                                          existing.isClip ? '已有片段' : '已生成',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: AppColors.greenDeep,
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (item.durationSeconds > 0) ...[
                                      const SizedBox(width: 8),
                                      Text(
                                        formatClock(item.duration),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.inkSoft,
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                    child: const Text('取消'),
                  ),
                  if (selectedExisting != null) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      key: const ValueKey('episode-picker-regenerate'),
                      onPressed: selectedExisting.isClip
                          ? () => Navigator.of(context).pop(
                              EpisodePickerSelection(
                                item: _selected,
                                regenerate: true,
                                existingEpisode: selectedExisting,
                              ),
                            )
                          : () => _confirmRegenerate(selectedExisting),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.inkSoft,
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                      child: Text(
                        selectedExisting.isClip ? '生成完整版 / 新片段' : '重新生成',
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const ValueKey('episode-picker-confirm'),
                    onPressed: () => Navigator.of(context).pop(
                      EpisodePickerSelection(
                        item: _selected,
                        regenerate: false,
                        existingEpisode: selectedExisting,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.onAccent,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      textStyle: const TextStyle(fontSize: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      selectedExisting != null
                          ? (selectedExisting.isClip ? '打开已有片段' : '打开精听')
                          : '开始生成第 ${_selected.index} 集',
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
}
