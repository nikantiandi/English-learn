import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../podcast/podcast_models.dart';
import '../services/local_source_history_store.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import 'ui_primitives.dart';

class EpisodePickerSelection {
  EpisodePickerSelection({
    required this.item,
    required this.regenerate,
    this.existingEpisode,
    List<ProbeEpisodeItem>? items,
  }) : items = List<ProbeEpisodeItem>.unmodifiable(
         items == null || items.isEmpty ? [item] : items,
       );

  final ProbeEpisodeItem item;
  final List<ProbeEpisodeItem> items;
  final bool regenerate;
  final Episode? existingEpisode;

  bool get isBatch => items.length > 1;
}

Future<EpisodePickerSelection?> showEpisodePickerDialog(
  BuildContext context, {
  required ProbeEpisodesResult result,
  required AppState app,
}) {
  return showDialog<EpisodePickerSelection>(
    context: context,
    barrierColor: context.palette.dialogBarrier,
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
  final Set<int> _checkedIndices = <int>{};

  @override
  void initState() {
    super.initState();
    final episodes = widget.result.episodes;
    _selected = episodes.firstWhere(
      (ep) => ep.index == widget.result.defaultIndex,
      orElse: () => episodes.first,
    );
  }

  void _toggleChecked(ProbeEpisodeItem item) {
    setState(() {
      if (!_checkedIndices.remove(item.index)) {
        _checkedIndices.add(item.index);
        _selected = item;
      } else if (_checkedIndices.length == 1) {
        final only = _checkedIndices.first;
        _selected = widget.result.episodes.firstWhere(
          (ep) => ep.index == only,
          orElse: () => _selected,
        );
      }
    });
  }

  List<ProbeEpisodeItem> get _checkedItems => [
    for (final ep in widget.result.episodes)
      if (_checkedIndices.contains(ep.index)) ep,
  ];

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

  LocalSourceHistoryEntry? _historyFor(ProbeEpisodeItem item) {
    return widget.app.findLocalTranscriptionRecord(
      sourceUrl: item.isDirectAudio ? item.audioUrl : item.url,
      sourceGuid: item.guid,
      page: item.isDirectAudio ? null : item.page,
    );
  }

  Future<void> _confirmRegenerate(Episode? existing) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '重新生成这一集？',
      message: '这一集已经生成过。重新生成会复用已有下载与转写缓存，但可能覆盖当前输出目录中的精听材料。',
      confirmLabel: '确认重新生成',
      cancelLabel: '取消',
      icon: Icons.refresh_rounded,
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
    final checkedItems = _checkedItems;
    final isBatchSelected = checkedItems.length > 1;
    final ungeneratedFiltered = [
      for (final item in filtered)
        if (_existingFor(item) == null) item,
    ];

    return Dialog(
      backgroundColor: context.palette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 600),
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
                    color: context.palette.greenDeep,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '选择要生成的分集',
                      style: AppTypography.sectionTitleFor(context.palette),
                    ),
                  ),
                  AppIconButton(
                    icon: Icons.close_rounded,
                    size: AppControlSizes.iconButtonCompact,
                    iconSize: 17,
                    tooltip: '关闭',
                    color: context.palette.muted,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (widget.result.title.isNotEmpty) widget.result.title,
                  '共 ${widget.result.episodes.length} 集，可单选或勾选多集批量排队',
                ].join(' · '),
                maxLines: 1,
                style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              AppSearchField(
                key: const ValueKey('episode-picker-filter'),
                controller: _filterController,
                hintText: '按集号或标题关键词筛选…',
                semanticLabel: '按集号或标题关键词筛选',
                onChanged: (_) => setState(() {}),
                onClear: () => setState(() {}),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (ungeneratedFiltered.isNotEmpty)
                    AppButton(
                      key: const ValueKey('episode-picker-select-ungenerated'),
                      label: '勾选未生成 (${ungeneratedFiltered.length})',
                      variant: AppButtonVariant.ghost,
                      size: AppButtonSize.compact,
                      onPressed: () => setState(() {
                        for (final ep in ungeneratedFiltered) {
                          _checkedIndices.add(ep.index);
                        }
                      }),
                    ),
                  if (filtered.isNotEmpty)
                    AppButton(
                      key: const ValueKey('episode-picker-select-all'),
                      label: '全选当前',
                      variant: AppButtonVariant.ghost,
                      size: AppButtonSize.compact,
                      onPressed: () => setState(() {
                        for (final ep in filtered) {
                          _checkedIndices.add(ep.index);
                        }
                      }),
                    ),
                  if (_checkedIndices.isNotEmpty)
                    AppButton(
                      key: const ValueKey('episode-picker-clear-checked'),
                      label: '清空勾选 (${_checkedIndices.length})',
                      variant: AppButtonVariant.ghost,
                      size: AppButtonSize.compact,
                      onPressed: () => setState(_checkedIndices.clear),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            '没有匹配的分集',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.palette.muted,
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
                          final isChecked = _checkedIndices.contains(
                            item.index,
                          );
                          final existing = _existingFor(item);
                          final history = _historyFor(item);
                          return _EpisodePickerRow(
                            item: item,
                            isSelected: isSelected,
                            isChecked: isChecked,
                            existing: existing,
                            history: history,
                            onTap: () => setState(() => _selected = item),
                            onToggleChecked: () => _toggleChecked(item),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppButton(
                    label: '取消',
                    variant: AppButtonVariant.ghost,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  if (!isBatchSelected && selectedExisting != null)
                    AppButton(
                      key: const ValueKey('episode-picker-regenerate'),
                      label: selectedExisting.isClip
                          ? '生成完整版 / 新片段'
                          : '重新生成',
                      variant: AppButtonVariant.secondary,
                      onPressed: selectedExisting.isClip
                          ? () => Navigator.of(context).pop(
                              EpisodePickerSelection(
                                item: _selected,
                                regenerate: true,
                                existingEpisode: selectedExisting,
                              ),
                            )
                          : () => _confirmRegenerate(selectedExisting),
                    ),
                  AppButton(
                    key: const ValueKey('episode-picker-confirm'),
                    label: isBatchSelected
                        ? '批量生成已选 ${checkedItems.length} 集'
                        : selectedExisting != null
                        ? (selectedExisting.isClip ? '打开已有片段' : '打开精听')
                        : '开始生成第 ${_selected.index} 集',
                    variant: AppButtonVariant.primary,
                    onPressed: () => Navigator.of(context).pop(
                      isBatchSelected
                          ? EpisodePickerSelection(
                              item: checkedItems.first,
                              items: checkedItems,
                              regenerate: false,
                            )
                          : EpisodePickerSelection(
                              item: _selected,
                              regenerate: false,
                              existingEpisode: selectedExisting,
                            ),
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

class _EpisodePickerRow extends StatefulWidget {
  const _EpisodePickerRow({
    required this.item,
    required this.isSelected,
    required this.isChecked,
    required this.existing,
    this.history,
    required this.onTap,
    required this.onToggleChecked,
  });

  final ProbeEpisodeItem item;
  final bool isSelected;
  final bool isChecked;
  final Episode? existing;
  final LocalSourceHistoryEntry? history;
  final VoidCallback onTap;
  final VoidCallback onToggleChecked;

  @override
  State<_EpisodePickerRow> createState() => _EpisodePickerRowState();
}

class _EpisodePickerRowState extends State<_EpisodePickerRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final isSelected = widget.isSelected || widget.isChecked;
    final existing = widget.existing;
    final history = widget.history;
    final titleText = item.title.isNotEmpty ? item.title : '第 ${item.index} 集';

    return Semantics(
      button: true,
      selected: isSelected,
      label: '第 ${item.index} 集，$titleText',
      child: Material(
        color: isSelected ? context.palette.greenSoft : context.palette.panel,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.md),
          splashFactory: NoSplash.splashFactory,
          hoverColor: isSelected ? context.palette.greenSoft : context.palette.hover,
          onTap: widget.onTap,
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(
                color: _focused
                    ? context.palette.focusRing
                    : (isSelected
                          ? context.palette.greenBorder
                          : context.palette.cardBorder),
                width: _focused ? 2.0 : 1.0,
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Checkbox(
                    key: ValueKey('episode-picker-check-${item.index}'),
                    value: widget.isChecked,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    onChanged: (_) => widget.onToggleChecked(),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected ? context.palette.panel : context.palette.panelTint,
                    borderRadius: BorderRadius.circular(AppRadii.xs),
                    border: Border.all(color: context.palette.cardBorder),
                  ),
                  child: Text(
                    '第 ${item.index} 集',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? context.palette.greenDeep
                          : context.palette.inkSoft,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    titleText,
                    maxLines: 1,
                    style: TextStyle(fontSize: 13, color: context.palette.ink),
                    overflow: TextOverflow.ellipsis,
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
                      color: context.palette.greenSoft,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      existing.isClip ? '已有片段' : '已生成',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.palette.greenDeep,
                      ),
                    ),
                  ),
                ] else if (history != null) ...[
                  const SizedBox(width: 8),
                  Tooltip(
                    message:
                        '曾于 ${formatSourceHistoryDate(history.processedAt)} 本地转写过，当前本地库已移除',
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: context.palette.panelTint,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: context.palette.cardBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.history_rounded,
                            size: 11.5,
                            color: context.palette.muted,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            history.isClip ? '曾转写片段' : '曾转写',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (item.durationSeconds > 0) ...[
                  const SizedBox(width: 8),
                  Text(
                    formatClock(item.duration),
                    style: TextStyle(
                      fontSize: 12,
                      color: context.palette.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
