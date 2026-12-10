import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../reader_colors.dart';

class ReaderToolbar extends StatelessWidget {
  const ReaderToolbar({
    super.key,
    required this.title,
    required this.percent,
    required this.settings,
    required this.colors,
    required this.showTools,
    required this.onBack,
    required this.onReadAll,
    required this.onFontChanged,
    required this.onWidthChanged,
    required this.onToggleLookup,
    required this.onToggleNotes,
    required this.onToggleBilingual,
    required this.onOpenSettings,
    required this.onSearch,
    required this.onOpenToc,
    required this.hasToc,
  });

  final String title;
  final double percent;
  final ReadingSettings settings;
  final ReaderColors colors;
  final bool showTools;
  final VoidCallback onBack;
  final VoidCallback onReadAll;
  final ValueChanged<double> onFontChanged;
  final ValueChanged<double> onWidthChanged;
  final VoidCallback onToggleLookup;
  final VoidCallback onToggleNotes;
  final VoidCallback onToggleBilingual;
  final VoidCallback onOpenSettings;
  final VoidCallback onSearch;
  final VoidCallback onOpenToc;
  final bool hasToc;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: '返回文章库',
            onPressed: onBack,
            icon: Icon(Icons.arrow_back, size: 19, color: colors.secondary),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: colors.text,
                ),
              ),
            ),
          ),
          Text(
            '${(percent * 100).round()}%',
            style: TextStyle(
              fontSize: 11.5,
              color: colors.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 6),
          if (hasToc)
            IconButton(
              key: const ValueKey('reading-toc-button'),
              tooltip: '文章目录',
              onPressed: onOpenToc,
              icon: Icon(
                Icons.format_list_bulleted,
                size: 18,
                color: colors.secondary,
              ),
            ),
          IconButton(
            key: const ValueKey('reading-search-button'),
            tooltip: '搜索本篇 (Ctrl+F)',
            onPressed: onSearch,
            icon: Icon(Icons.search, size: 18, color: colors.secondary),
          ),
          IconButton(
            key: const ValueKey('reading-read-all'),
            tooltip: '全文朗读',
            onPressed: onReadAll,
            icon: Icon(Icons.auto_stories, size: 18, color: colors.secondary),
          ),
          IconButton(
            tooltip: '缩小字号',
            onPressed: settings.fontSize <= 13 ? null : () => onFontChanged(-1),
            icon: Icon(
              Icons.text_decrease,
              size: 18,
              color: settings.fontSize <= 13
                  ? colors.muted.withValues(alpha: 0.45)
                  : colors.secondary,
            ),
          ),
          IconButton(
            tooltip: '放大字号',
            onPressed: settings.fontSize >= 24 ? null : () => onFontChanged(1),
            icon: Icon(
              Icons.text_increase,
              size: 18,
              color: settings.fontSize >= 24
                  ? colors.muted.withValues(alpha: 0.45)
                  : colors.secondary,
            ),
          ),
          PopupMenuButton<double>(
            tooltip: '阅读宽度',
            color: colors.panel,
            icon: Icon(
              Icons.view_agenda_outlined,
              size: 18,
              color: colors.secondary,
            ),
            onSelected: onWidthChanged,
            itemBuilder: (context) => [
              for (final entry in const [
                (width: 640.0, label: '窄'),
                (width: 760.0, label: '中'),
                (width: 920.0, label: '宽'),
              ])
                PopupMenuItem(
                  value: entry.width,
                  child: Text(
                    entry.label,
                    style: TextStyle(color: colors.text),
                  ),
                ),
            ],
          ),
          Semantics(
            toggled: settings.bilingualMode,
            child: IconButton(
              key: const ValueKey('reading-toggle-bilingual'),
              tooltip: settings.bilingualMode ? '关闭段落双语' : '开启段落双语',
              onPressed: onToggleBilingual,
              icon: Icon(
                settings.bilingualMode
                    ? Icons.subtitles
                    : Icons.subtitles_outlined,
                size: 18,
                color: settings.bilingualMode
                    ? colors.accent
                    : colors.secondary,
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('reading-settings-button'),
            tooltip: '阅读设置',
            onPressed: onOpenSettings,
            icon: Icon(Icons.tune, size: 18, color: colors.secondary),
          ),
          Semantics(
            toggled: settings.lookupEnabled,
            child: IconButton(
              tooltip: settings.lookupEnabled ? '关闭点词查词' : '开启点词查词',
              onPressed: onToggleLookup,
              icon: Icon(
                settings.lookupEnabled
                    ? Icons.translate_rounded
                    : Icons.translate_outlined,
                size: 18,
                color: settings.lookupEnabled ? colors.accent : colors.muted,
              ),
            ),
          ),
          Semantics(
            toggled: showTools,
            child: IconButton(
              key: const ValueKey('reading-toggle-tools'),
              tooltip: '本篇笔记与生词',
              onPressed: onToggleNotes,
              icon: Icon(
                showTools ? Icons.sticky_note_2 : Icons.sticky_note_2_outlined,
                size: 18,
                color: showTools ? colors.accent : colors.secondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ReaderFocusExitButton extends StatelessWidget {
  const ReaderFocusExitButton({
    super.key,
    required this.colors,
    required this.onPressed,
  });

  final ReaderColors colors;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colors.panel,
      borderRadius: BorderRadius.circular(10),
      elevation: 4,
      child: IconButton(
        key: const ValueKey('reading-exit-focus'),
        tooltip: '退出专注模式',
        onPressed: onPressed,
        icon: Icon(Icons.fullscreen_exit, size: 18, color: colors.secondary),
      ),
    );
  }
}
