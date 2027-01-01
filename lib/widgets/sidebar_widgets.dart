import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import 'ui_primitives.dart';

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
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        return Stack(
          alignment: Alignment.centerRight,
          children: [
            AppSearchField(
              key: const ValueKey('library-search-field'),
              controller: controller,
              hintText: '搜索标题或来源',
              semanticLabel: '搜索标题或来源',
              backgroundColor: context.palette.panel.withValues(alpha: 0.85),
              onChanged: onChanged,
              onClear: onClear,
            ),
            if (value.text.isNotEmpty)
              Positioned(
                right: 2,
                top: 2,
                width: 32,
                height: 32,
                child: GestureDetector(
                  key: const ValueKey('library-search-clear'),
                  behavior: HitTestBehavior.translucent,
                  onTap: () {
                    controller.clear();
                    onChanged('');
                    onClear();
                  },
                  child: const SizedBox.expand(),
                ),
              ),
          ],
        );
      },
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
      color: context.palette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: context.palette.border),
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
                      ? context.palette.greenDeep
                      : context.palette.inkSoft,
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
                          fontSize: 13,
                          color: option == mode
                              ? context.palette.ink
                              : context.palette.inkSoft,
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
                        style: TextStyle(
                          fontSize: 11.5,
                          color: context.palette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (option == mode)
                  Icon(Icons.check, size: 14, color: context.palette.greenDeep),
              ],
            ),
          ),
        PopupMenuDivider(height: 1, color: context.palette.cardBorder),
        PopupMenuItem<LibrarySortMode>(
          enabled: false,
          height: 30,
          child: Text(
            '自定义排序下可拖动分集右侧手柄',
            style: TextStyle(fontSize: 11.5, color: context.palette.muted),
          ),
        ),
      ],
    );
    if (selected != null) onSelected(selected);
  }

  @override
  Widget build(BuildContext context) {
    return AppIconButton(
      key: const ValueKey('library-sort-button'),
      icon: Icons.swap_vert,
      size: AppControlSizes.iconButtonCompact,
      iconSize: 16,
      color: context.palette.inkSoft,
      tooltip: '排序：${mode.label}',
      semanticLabel: '排序方式，当前${mode.label}',
      onPressed: () => _openMenu(context),
    );
  }
}

class SeriesFolderTile extends StatefulWidget {
  const SeriesFolderTile({
    super.key,
    required this.series,
    required this.count,
    required this.expanded,
    required this.onTap,
    this.onMorePressed,
  });

  final String series;
  final int count;
  final bool expanded;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onMorePressed;

  @override
  State<SeriesFolderTile> createState() => _SeriesFolderTileState();
}

class _SeriesFolderTileState extends State<SeriesFolderTile> {
  bool _hovered = false;
  bool _focused = false;
  bool _moreFocused = false;

  void _triggerMore(BuildContext buttonContext) {
    final box = buttonContext.findRenderObject();
    if (box is! RenderBox) return;
    final pos = box.localToGlobal(Offset(box.size.width / 2, box.size.height));
    widget.onMorePressed?.call(pos);
  }

  @override
  Widget build(BuildContext context) {
    final showMore =
        (_hovered || _focused || _moreFocused) && widget.onMorePressed != null;
    return Semantics(
      button: true,
      label: '${widget.series}，${widget.count} 集，${widget.expanded ? '已展开' : '已收起'}',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.sm),
            splashFactory: NoSplash.splashFactory,
            hoverColor: context.palette.hover,
            onTap: widget.onTap,
            onFocusChange: (focused) {
              if (_focused != focused) setState(() => _focused = focused);
            },
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: _focused
                    ? Border.all(color: context.palette.focusRing, width: 2.0)
                    : null,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  child: Row(
                    children: [
                      AnimatedRotation(
                        turns: widget.expanded ? 0 : -0.25,
                        duration: const Duration(milliseconds: 140),
                        child: Icon(
                          Icons.expand_more,
                          size: 14,
                          color: context.palette.muted,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        widget.expanded
                            ? Icons.folder_open
                            : Icons.folder_outlined,
                        size: 15,
                        color: widget.expanded
                            ? context.palette.greenDeep
                            : context.palette.muted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          widget.series,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: context.palette.inkSoft,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      if (showMore)
                        Focus(
                          skipTraversal: true,
                          onFocusChange: (focused) {
                            if (_moreFocused != focused) {
                              setState(() => _moreFocused = focused);
                            }
                          },
                          child: Builder(
                            builder: (buttonContext) => AppIconButton(
                              icon: Icons.more_horiz,
                              size: 30,
                              iconSize: 15,
                              tooltip: '系列操作',
                              semanticLabel: '系列操作',
                              color: context.palette.inkSoft,
                              onPressed: () => _triggerMore(buttonContext),
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          height: 30,
                          child: Center(
                            child: Text(
                              '${widget.count}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.palette.muted,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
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
          Semantics(
            header: true,
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: context.palette.muted,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class NavTile extends StatefulWidget {
  const NavTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<NavTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.compact) {
      return Semantics(
        button: true,
        selected: widget.selected,
        label: widget.label,
        child: Tooltip(
          message: widget.label,
          child: TactilePress(
            pressedScale: 0.95,
            child: Material(
              color: widget.selected ? context.palette.navActive : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                splashFactory: NoSplash.splashFactory,
                hoverColor: context.palette.hover,
                onTap: widget.onTap,
                onFocusChange: (focused) {
                  if (_focused != focused) setState(() => _focused = focused);
                },
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: _focused
                        ? Border.all(color: context.palette.focusRing, width: 2.0)
                        : null,
                  ),
                  child: SizedBox(
                    width: 40,
                    height: 38,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (widget.selected)
                          Positioned(
                            left: 0,
                            top: 9,
                            bottom: 9,
                            child: Container(
                              width: 3,
                              decoration: BoxDecoration(
                                color: context.palette.accent,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        Icon(
                          widget.icon,
                          size: 18,
                          color: widget.selected
                              ? context.palette.ink
                              : context.palette.inkSoft,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: TactilePress(
        pressedScale: 0.98,
        child: Material(
          color: widget.selected ? context.palette.navActive : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            splashFactory: NoSplash.splashFactory,
            hoverColor: context.palette.hover,
            onTap: widget.onTap,
            onFocusChange: (focused) {
              if (_focused != focused) setState(() => _focused = focused);
            },
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                border: _focused
                    ? Border.all(color: context.palette.focusRing, width: 2.0)
                    : null,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 140),
                      width: 3,
                      height: widget.selected ? 14 : 0,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: context.palette.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    Icon(
                      widget.icon,
                      size: 16,
                      color: widget.selected ? context.palette.ink : context.palette.inkSoft,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: widget.selected
                              ? context.palette.ink
                              : context.palette.inkSoft,
                          fontWeight: widget.selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EpisodeTile extends StatefulWidget {
  const EpisodeTile({
    super.key,
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.progress,
    this.completed = false,
    this.trailing,
    this.onMorePressed,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final double? progress;
  final bool completed;
  final Widget? trailing;
  final ValueChanged<Offset>? onMorePressed;

  @override
  State<EpisodeTile> createState() => _EpisodeTileState();
}

class _EpisodeTileState extends State<EpisodeTile> {
  bool _hovered = false;
  bool _focused = false;
  bool _moreFocused = false;

  void _triggerMore(BuildContext buttonContext) {
    final box = buttonContext.findRenderObject();
    if (box is! RenderBox) return;
    final pos = box.localToGlobal(Offset(box.size.width / 2, box.size.height));
    widget.onMorePressed?.call(pos);
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final showMore =
        widget.onMorePressed != null &&
        (_hovered || _focused || _moreFocused);
    return Semantics(
      button: true,
      selected: widget.selected,
      label: '${widget.title}，${widget.subtitle}',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: widget.selected ? context.palette.navActive : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.sm),
            splashFactory: NoSplash.splashFactory,
            hoverColor: context.palette.hover,
            onTap: widget.onTap,
            onFocusChange: (focused) {
              if (_focused != focused) setState(() => _focused = focused);
            },
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: _focused
                    ? Border.all(color: context.palette.focusRing, width: 2.0)
                    : null,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 140),
                      width: 3,
                      height: widget.selected ? 18 : 0,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: context.palette.greenDeep,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                    ),
                    Icon(
                      widget.completed
                          ? Icons.check_circle_outline
                          : Icons.description_outlined,
                      size: 14,
                      color: widget.selected || widget.completed
                          ? context.palette.greenDeep
                          : context.palette.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.25,
                              fontWeight: widget.selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: widget.selected
                                  ? context.palette.ink
                                  : context.palette.inkSoft,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            widget.subtitle,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.25,
                              color: context.palette.muted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (widget.progress != null) ...[
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: widget.progress!.clamp(0.0, 1.0),
                                minHeight: 2.5,
                                backgroundColor: context.palette.border,
                                color: widget.completed
                                    ? context.palette.greenDeep
                                    : context.palette.green,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (showMore) ...[
                      const SizedBox(width: 2),
                      Focus(
                        skipTraversal: true,
                        onFocusChange: (focused) {
                          if (_moreFocused != focused) {
                            setState(() => _moreFocused = focused);
                          }
                        },
                        child: Builder(
                          builder: (buttonContext) => AppIconButton(
                            icon: Icons.more_horiz,
                            size: 28,
                            iconSize: 15,
                            tooltip: '更多操作',
                            semanticLabel: '更多操作',
                            color: context.palette.inkSoft,
                            onPressed: () => _triggerMore(buttonContext),
                          ),
                        ),
                      ),
                    ],
                    if (widget.trailing != null) ...[
                      const SizedBox(width: 2),
                      widget.trailing!,
                    ],
                  ],
                ),
              ),
            ),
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
      backgroundColor: context.palette.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        widget.title,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: context.palette.ink,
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
              style: TextStyle(
                fontSize: 12.5,
                height: 1.7,
                color: context.palette.inkSoft,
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
              style: TextStyle(fontSize: 13, color: context.palette.ink),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: context.palette.panel,
                prefixIcon: Icon(
                  Icons.folder_outlined,
                  size: 16,
                  color: context.palette.muted,
                ),
                prefixIconConstraints: const BoxConstraints(minWidth: 34),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: context.palette.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: context.palette.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: context.palette.green),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: context.palette.danger,
                ),
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      actions: [
        TactilePress(
          enabled: !_saving,
          child: TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(false),
            style: TextButton.styleFrom(
              foregroundColor: context.palette.inkSoft,
              textStyle: const TextStyle(fontSize: 12),
            ),
            child: const Text('取消'),
          ),
        ),
        TactilePress(
          enabled: !_saving,
          child: FilledButton(
            key: const ValueKey('rename-folder-save'),
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(_saving ? '保存中…' : '保存'),
          ),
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
    this.shortcutKeys,
    this.showBadge = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool selected;
  final List<String>? shortcutKeys;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    final keys = shortcutKeys;
    final hasShortcuts = keys != null && keys.isNotEmpty;
    final rawButton = AppIconButton(
      icon: icon,
      size: AppControlSizes.iconButtonCompact,
      iconSize: 17,
      active: selected,
      activeColor: context.palette.ink,
      backgroundColor: selected ? context.palette.navActive : null,
      borderColor: selected ? context.palette.border : null,
      tooltip: hasShortcuts ? null : tooltip,
      semanticLabel: tooltip,
      onPressed: onTap,
    );
    final button = showBadge
        ? Stack(
            clipBehavior: Clip.none,
            children: [
              rawButton,
              Positioned(
                top: 4,
                right: 4,
                child: IgnorePointer(
                  child: Container(
                    key: const ValueKey('footer-icon-badge'),
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: context.palette.danger,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: context.palette.bg,
                        width: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )
        : rawButton;

    if (!hasShortcuts) return button;

    return Tooltip(
      richMessage: TextSpan(
        children: [
          TextSpan(text: tooltip),
          const WidgetSpan(child: SizedBox(width: 8)),
          for (var i = 0; i < keys.length; i++) ...[
            if (i > 0) const WidgetSpan(child: SizedBox(width: 3)),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: context.palette.isDark
                      ? context.palette.panel
                      : Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: context.palette.isDark
                        ? context.palette.border
                        : Colors.white.withValues(alpha: 0.24),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  keys[i],
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.15,
                    fontWeight: FontWeight.w500,
                    color: context.palette.isDark ? context.palette.ink : Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      child: button,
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
    this.onMorePressed,
  });

  final Episode episode;
  final Widget? trailing;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onMorePressed;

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
      onMorePressed: onMorePressed,
      onTap: onTap,
    );
  }
}
