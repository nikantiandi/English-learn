import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';

class LibrarySearchField extends StatelessWidget {
  const LibrarySearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final hasText = controller.text.isNotEmpty;
    return Container(
      height: 30,
      padding: const EdgeInsets.only(left: 8, right: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.search, size: 14, color: AppColors.muted),
          const SizedBox(width: 5),
          Expanded(
            child: TextField(
              key: const ValueKey('library-search-field'),
              controller: controller,
              onChanged: onChanged,
              cursorColor: AppColors.greenDeep,
              cursorHeight: 12,
              style: const TextStyle(fontSize: 11.5, color: AppColors.ink),
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: '搜索标题或来源',
                hintStyle: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ),
          ),
          if (hasText)
            Tooltip(
              message: '清除搜索',
              child: InkWell(
                key: const ValueKey('library-search-clear'),
                borderRadius: BorderRadius.circular(5),
                onTap: onClear,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close, size: 12, color: AppColors.muted),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class RecentEntry {
  const RecentEntry.folder(this.series, this.count, this.expanded)
    : episode = null;

  const RecentEntry.episode(this.series, this.episode)
    : count = 0,
      expanded = true;

  final String series;
  final int count;
  final Episode? episode;
  final bool expanded;

  bool get isFolder => episode == null;
}

class LibrarySortButton extends StatelessWidget {
  const LibrarySortButton({
    super.key,
    required this.mode,
    required this.onSelected,
  });

  final LibrarySortMode mode;
  final ValueChanged<LibrarySortMode> onSelected;

  static IconData _iconFor(LibrarySortMode mode) => switch (mode) {
    LibrarySortMode.time => Icons.schedule,
    LibrarySortMode.episode => Icons.format_list_numbered,
    LibrarySortMode.name => Icons.sort_by_alpha,
    LibrarySortMode.custom => Icons.drag_indicator,
  };

  Future<void> _openMenu(BuildContext context) async {
    final box = context.findRenderObject();
    final overlay = Overlay.of(
      context,
      rootOverlay: true,
    ).context.findRenderObject();
    if (box is! RenderBox || overlay is! RenderBox) return;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final position = RelativeRect.fromLTRB(
      topLeft.dx,
      topLeft.dy + box.size.height + 3,
      overlay.size.width - topLeft.dx - box.size.width,
      overlay.size.height - topLeft.dy - box.size.height - 3,
    );

    final selected = await showMenu<LibrarySortMode>(
      context: context,
      position: position,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.border),
      ),
      constraints: const BoxConstraints(minWidth: 240),
      items: [
        for (final option in LibrarySortMode.values)
          PopupMenuItem<LibrarySortMode>(
            value: option,
            height: 46,
            child: Row(
              children: [
                Icon(
                  _iconFor(option),
                  size: 15,
                  color: option == mode
                      ? AppColors.greenDeep
                      : AppColors.inkSoft,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        option.label,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: option == mode
                              ? AppColors.ink
                              : AppColors.inkSoft,
                          fontWeight: option == mode
                              ? FontWeight.w500
                              : FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        option.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (option == mode)
                  const Icon(Icons.check, size: 14, color: AppColors.greenDeep),
              ],
            ),
          ),
        const PopupMenuDivider(height: 1, color: AppColors.cardBorder),
        const PopupMenuItem<LibrarySortMode>(
          enabled: false,
          height: 30,
          child: Text(
            '自定义排序下可拖动分集右侧手柄',
            style: TextStyle(fontSize: 10, color: AppColors.muted),
          ),
        ),
      ],
    );
    if (selected != null) onSelected(selected);
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '排序：${mode.label}',
      waitDuration: const Duration(milliseconds: 300),
      child: InkWell(
        key: const ValueKey('library-sort-button'),
        borderRadius: BorderRadius.circular(6),
        hoverColor: AppColors.hover,
        onTap: () => _openMenu(context),
        child: const Padding(
          padding: EdgeInsets.all(3),
          child: Icon(Icons.swap_vert, size: 14, color: AppColors.muted),
        ),
      ),
    );
  }
}

class SeriesFolderTile extends StatelessWidget {
  const SeriesFolderTile({
    super.key,
    required this.series,
    required this.count,
    required this.expanded,
    required this.onTap,
  });

  final String series;
  final int count;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        hoverColor: AppColors.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              AnimatedRotation(
                turns: expanded ? 0 : -0.25,
                duration: const Duration(milliseconds: 140),
                child: const Icon(
                  Icons.expand_more,
                  size: 14,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                expanded ? Icons.folder_open : Icons.folder_outlined,
                size: 15,
                color: expanded ? AppColors.greenDeep : AppColors.muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  series,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkSoft,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '$count',
                style: const TextStyle(fontSize: 10, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Text(
            text,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.muted,
              letterSpacing: 0.3,
            ),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class NavTile extends StatelessWidget {
  const NavTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.navActive : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        hoverColor: AppColors.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? AppColors.ink : AppColors.inkSoft,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: selected ? AppColors.ink : AppColors.inkSoft,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EpisodeTile extends StatelessWidget {
  const EpisodeTile({
    super.key,
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.progress,
    this.completed = false,
    this.trailing,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final double? progress;
  final bool completed;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.navActive : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        hoverColor: AppColors.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              const Icon(
                Icons.description_outlined,
                size: 14,
                color: AppColors.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                    if (progress != null) ...[
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progress!.clamp(0.0, 1.0),
                          minHeight: 2,
                          backgroundColor: const Color(0xFFE7E4D3),
                          color: completed
                              ? AppColors.greenDeep
                              : AppColors.green,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 2), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

class RenameFolderDialog extends StatefulWidget {
  const RenameFolderDialog({
    super.key,
    required this.title,
    required this.description,
    required this.initialName,
    required this.onRename,
  });

  final String title;
  final String description;
  final String initialName;
  final Future<String?> Function(String name) onRename;

  @override
  State<RenameFolderDialog> createState() => _RenameFolderDialogState();
}

class _RenameFolderDialogState extends State<RenameFolderDialog> {
  late final TextEditingController _controller;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName)
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: widget.initialName.length,
      );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '名称不能为空。');
      return;
    }
    if (name == widget.initialName) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onRename(name);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('rename-folder-dialog'),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        widget.title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AppColors.ink,
        ),
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.description,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.7,
                color: AppColors.inkSoft,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('rename-folder-field'),
              controller: _controller,
              autofocus: true,
              enabled: !_saving,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              style: const TextStyle(fontSize: 13, color: AppColors.ink),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                prefixIcon: const Icon(
                  Icons.folder_outlined,
                  size: 16,
                  color: AppColors.muted,
                ),
                prefixIconConstraints: const BoxConstraints(minWidth: 34),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFFE7E5D1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFFE7E5D1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: AppColors.green),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: AppColors.danger,
                ),
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.inkSoft,
            textStyle: const TextStyle(fontSize: 12),
          ),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const ValueKey('rename-folder-save'),
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 34),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            textStyle: const TextStyle(fontSize: 12),
          ),
          child: Text(_saving ? '保存中…' : '保存'),
        ),
      ],
    );
  }
}

class FooterIcon extends StatelessWidget {
  const FooterIcon({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: selected ? AppColors.navActive : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(
              icon,
              size: 15,
              color: selected ? AppColors.ink : AppColors.inkSoft,
            ),
          ),
        ),
      ),
    );
  }
}

/// 仅订阅单集的选中态与进度展示字段，切集或每 5 秒落盘进度时只更新受影响的行，不重建整个侧栏。
class EpisodeProgressTile extends StatelessWidget {
  const EpisodeProgressTile({
    super.key,
    required this.episode,
    required this.trailing,
    required this.onTap,
  });

  final Episode episode;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final info = context
        .select<
          AppState,
          ({
            bool selected,
            bool hasStarted,
            bool completed,
            int progressPercent,
            double ratio,
            int starredCount,
          })
        >((app) {
          final selected =
              app.view == AppView.study &&
              app.activeEpisode?.dirPath == episode.dirPath;
          final progress = app.progressForEpisode(episode.dirPath);
          if (progress == null) {
            return (
              selected: selected,
              hasStarted: false,
              completed: false,
              progressPercent: 0,
              ratio: 0.0,
              starredCount: 0,
            );
          }
          return (
            selected: selected,
            hasStarted: progress.hasStarted,
            completed: progress.completed,
            progressPercent: progress.progressPercent,
            ratio: progress.hasStarted ? progress.progressRatio : 0.0,
            starredCount: progress.starredIndices.length,
          );
        });

    final subtitleParts = <String>[
      formatDateLabel(episode.updatedAt),
      if (info.completed)
        '已听完'
      else if (info.hasStarted && info.progressPercent > 0)
        '已听 ${info.progressPercent}%',
      if (info.starredCount > 0) '★${info.starredCount}',
    ];

    return EpisodeTile(
      selected: info.selected,
      title: episode.title,
      subtitle: subtitleParts.join(' · '),
      progress: info.hasStarted ? info.ratio : null,
      completed: info.completed,
      trailing: trailing,
      onTap: onTap,
    );
  }
}
