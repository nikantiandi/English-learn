import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../podcast_filters.dart';

class PodcastFilterBar extends StatelessWidget {
  const PodcastFilterBar({
    super.key,
    required this.state,
    required this.onChanged,
    this.showEpisodeFilters = true,
  });

  final PodcastFilterState state;
  final ValueChanged<PodcastFilterState> onChanged;
  final bool showEpisodeFilters;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _FilterDropDown<PodcastDifficulty>(
          label: state.difficulty.label,
          value: state.difficulty,
          options: const {
            PodcastDifficulty.all: '全部难度',
            PodcastDifficulty.beginner: '入门',
            PodcastDifficulty.intermediate: '中级',
            PodcastDifficulty.advanced: '高级',
          },
          onChanged: (value) => onChanged(state.copyWith(difficulty: value)),
        ),
        _FilterDropDown<PodcastAccent>(
          label: state.accent.label,
          value: state.accent,
          options: const {
            PodcastAccent.all: '全部口音',
            PodcastAccent.british: '英式',
            PodcastAccent.american: '美式',
          },
          onChanged: (value) => onChanged(state.copyWith(accent: value)),
        ),
        if (showEpisodeFilters) ...[
          _FilterDropDown<PodcastDurationFilter>(
            label: state.duration.label,
            value: state.duration,
            options: const {
              PodcastDurationFilter.all: '全部时长',
              PodcastDurationFilter.short: '10 分钟内',
              PodcastDurationFilter.medium: '10–30 分钟',
              PodcastDurationFilter.long: '30 分钟以上',
            },
            onChanged: (value) => onChanged(state.copyWith(duration: value)),
          ),
          _FilterDropDown<PodcastDateFilter>(
            label: state.date.label,
            value: state.date,
            options: const {
              PodcastDateFilter.all: '全部日期',
              PodcastDateFilter.week: '近 7 天',
              PodcastDateFilter.month: '近 30 天',
              PodcastDateFilter.year: '今年',
            },
            onChanged: (value) => onChanged(state.copyWith(date: value)),
          ),
          _FilterDropDown<PodcastGenerationFilter>(
            label: state.generation.label,
            value: state.generation,
            options: const {
              PodcastGenerationFilter.all: '全部状态',
              PodcastGenerationFilter.generated: '已生成',
              PodcastGenerationFilter.ungenerated: '未生成',
            },
            onChanged: (value) => onChanged(state.copyWith(generation: value)),
          ),
        ],
        _FilterDropDown<PodcastSort>(
          label:
              (showEpisodeFilters ||
                  state.sort == PodcastSort.recommended ||
                  state.sort == PodcastSort.title)
              ? state.sort.label
              : PodcastSort.recommended.label,
          value:
              (showEpisodeFilters ||
                  state.sort == PodcastSort.recommended ||
                  state.sort == PodcastSort.title)
              ? state.sort
              : PodcastSort.recommended,
          options: showEpisodeFilters
              ? const {
                  PodcastSort.recommended: '默认排序',
                  PodcastSort.newest: '最新优先',
                  PodcastSort.oldest: '最早优先',
                  PodcastSort.durationAsc: '时长从短到长',
                  PodcastSort.durationDesc: '时长从长到短',
                  PodcastSort.title: '标题排序',
                }
              : const {
                  PodcastSort.recommended: '默认排序',
                  PodcastSort.title: '标题排序',
                },
          onChanged: (value) => onChanged(state.copyWith(sort: value)),
        ),
        if (state.hasActiveFilters)
          TextButton(
            onPressed: () => onChanged(const PodcastFilterState()),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.greenDeep,
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              textStyle: const TextStyle(fontSize: 11),
            ),
            child: const Text('重置筛选'),
          ),
      ],
    );
  }
}

class _FilterDropDown<T> extends StatelessWidget {
  const _FilterDropDown({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      tooltip: label,
      position: PopupMenuPosition.under,
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final entry in options.entries)
          PopupMenuItem<T>(
            value: entry.key,
            height: 32,
            child: Row(
              children: [
                if (entry.key == value)
                  const Icon(Icons.check, size: 13, color: AppColors.greenDeep)
                else
                  const SizedBox(width: 13),
                const SizedBox(width: 6),
                Text(entry.value, style: const TextStyle(fontSize: 11.5)),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.panelTint,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: AppColors.inkSoft),
            ),
            const SizedBox(width: 3),
            const Icon(Icons.expand_more, size: 12, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
