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
    final clampedPercent = percent.clamp(0.0, 1.0);
    return Container(
      height: 54,
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(bottom: BorderSide(color: colors.cardBorder)),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                _iconButton(
                  tooltip: '返回文章库',
                  onPressed: onBack,
                  icon: Icons.arrow_back,
                  color: colors.secondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.panelTint,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Text(
                    '${(clampedPercent * 100).round()}%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: colors.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (hasToc)
                  _iconButton(
                    key: const ValueKey('reading-toc-button'),
                    tooltip: '文章目录',
                    onPressed: onOpenToc,
                    icon: Icons.format_list_bulleted,
                    color: colors.secondary,
                  ),
                _iconButton(
                  key: const ValueKey('reading-search-button'),
                  tooltip: '搜索本篇 (Ctrl+F)',
                  onPressed: onSearch,
                  icon: Icons.search,
                  color: colors.secondary,
                ),
                _iconButton(
                  key: const ValueKey('reading-read-all'),
                  tooltip: '全文朗读',
                  onPressed: onReadAll,
                  icon: Icons.auto_stories,
                  color: colors.secondary,
                ),
                _divider(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.panelTint,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _iconButton(
                        tooltip: '缩小字号',
                        onPressed: settings.fontSize <= 13
                            ? null
                            : () => onFontChanged(-1),
                        icon: Icons.text_decrease,
                        size: 16,
                        buttonSize: 28,
                        color: settings.fontSize <= 13
                            ? colors.muted.withValues(alpha: 0.45)
                            : colors.secondary,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Text(
                          '${settings.fontSize.round()}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: colors.muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      _iconButton(
                        tooltip: '放大字号',
                        onPressed: settings.fontSize >= 24
                            ? null
                            : () => onFontChanged(1),
                        icon: Icons.text_increase,
                        size: 16,
                        buttonSize: 28,
                        color: settings.fontSize >= 24
                            ? colors.muted.withValues(alpha: 0.45)
                            : colors.secondary,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 2),
                PopupMenuButton<double>(
                  tooltip: '阅读宽度',
                  color: colors.panel,
                  constraints: const BoxConstraints(minWidth: 96),
                  onSelected: onWidthChanged,
                  itemBuilder: (context) => [
                    for (final entry in const [
                      (width: 640.0, label: '窄'),
                      (width: 760.0, label: '中'),
                      (width: 920.0, label: '宽'),
                    ])
                      PopupMenuItem(
                        value: entry.width,
                        child: Row(
                          children: [
                            if ((settings.contentWidth - entry.width).abs() < 1)
                              Icon(Icons.check, size: 14, color: colors.accent)
                            else
                              const SizedBox(width: 14),
                            const SizedBox(width: 6),
                            Text(
                              entry.label,
                              style: TextStyle(color: colors.text),
                            ),
                          ],
                        ),
                      ),
                  ],
                  child: SizedBox(
                    width: 32,
                    height: 32,
                    child: Icon(
                      Icons.view_agenda_outlined,
                      size: 17,
                      color: colors.secondary,
                    ),
                  ),
                ),
                _iconButton(
                  key: const ValueKey('reading-settings-button'),
                  tooltip: '阅读设置',
                  onPressed: onOpenSettings,
                  icon: Icons.tune,
                  color: colors.secondary,
                ),
                _divider(),
                _toggleIconButton(
                  key: const ValueKey('reading-toggle-bilingual'),
                  toggled: settings.bilingualMode,
                  tooltip: settings.bilingualMode ? '关闭段落双语' : '开启段落双语',
                  onPressed: onToggleBilingual,
                  icon: settings.bilingualMode
                      ? Icons.subtitles
                      : Icons.subtitles_outlined,
                ),
                const SizedBox(width: 3),
                _toggleIconButton(
                  toggled: settings.lookupEnabled,
                  tooltip: settings.lookupEnabled ? '关闭点词查词' : '开启点词查词',
                  onPressed: onToggleLookup,
                  icon: settings.lookupEnabled
                      ? Icons.translate_rounded
                      : Icons.translate_outlined,
                ),
                const SizedBox(width: 3),
                _toggleIconButton(
                  key: const ValueKey('reading-toggle-tools'),
                  toggled: showTools,
                  tooltip: '本篇笔记与生词',
                  onPressed: onToggleNotes,
                  icon: showTools
                      ? Icons.sticky_note_2
                      : Icons.sticky_note_2_outlined,
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 2,
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  key: const ValueKey('reading-progress-bar'),
                  widthFactor: clampedPercent,
                  child: ColoredBox(
                    color: colors.accent.withValues(alpha: 0.72),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() {
    return Container(
      width: 1,
      height: 18,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: colors.cardBorder,
    );
  }

  Widget _iconButton({
    Key? key,
    required String tooltip,
    required VoidCallback? onPressed,
    required IconData icon,
    required Color color,
    double size = 17,
    double buttonSize = 32,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onPressed,
      constraints: BoxConstraints.tightFor(
        width: buttonSize,
        height: buttonSize,
      ),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        hoverColor: colors.hover,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: Icon(icon, size: size, color: color),
    );
  }

  Widget _toggleIconButton({
    Key? key,
    required bool toggled,
    required String tooltip,
    required VoidCallback onPressed,
    required IconData icon,
  }) {
    return Semantics(
      toggled: toggled,
      child: IconButton(
        key: key,
        tooltip: tooltip,
        onPressed: onPressed,
        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          backgroundColor: toggled ? colors.accentSoft : Colors.transparent,
          hoverColor: toggled ? colors.accentSoft : colors.hover,
          side: toggled ? BorderSide(color: colors.accentBorder) : null,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        icon: Icon(
          icon,
          size: 17,
          color: toggled ? colors.accent : colors.secondary,
        ),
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
