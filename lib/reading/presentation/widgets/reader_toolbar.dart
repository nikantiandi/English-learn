import 'package:material_ui/material_ui.dart';

import '../../../theme.dart';
import '../../../widgets/ui_primitives.dart';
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
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
                      fontSize: 12,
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
                _iconButton(
                  key: const ValueKey('reading-settings-button'),
                  tooltip: '页面阅读设置',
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
    double buttonSize = AppControlSizes.iconButtonCompact,
  }) {
    return AppIconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onPressed,
      icon: icon,
      size: buttonSize,
      iconSize: size,
      color: color,
      focusRingColor: colors.focusRing,
    );
  }

  Widget _toggleIconButton({
    Key? key,
    required bool toggled,
    required String tooltip,
    required VoidCallback onPressed,
    required IconData icon,
  }) {
    return AppIconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onPressed,
      icon: icon,
      size: AppControlSizes.iconButtonCompact,
      iconSize: 17,
      active: toggled,
      color: colors.secondary,
      activeColor: colors.accent,
      backgroundColor: toggled ? colors.accentSoft : Colors.transparent,
      borderColor: toggled ? colors.accentBorder : null,
      focusRingColor: colors.focusRing,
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
      borderRadius: BorderRadius.circular(AppRadii.md),
      elevation: 4,
      child: AppIconButton(
        key: const ValueKey('reading-exit-focus'),
        tooltip: '退出专注模式',
        onPressed: onPressed,
        icon: Icons.fullscreen_exit,
        size: AppControlSizes.iconButton,
        iconSize: 18,
        color: colors.secondary,
        focusRingColor: colors.focusRing,
      ),
    );
  }
}
