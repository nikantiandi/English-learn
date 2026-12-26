import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';

/// Opens the persisted reading typography, theme, lookup, and focus settings sheet.
Future<void> showReaderDisplaySettingsSheet(
  BuildContext context, {
  bool? focusMode,
  ValueChanged<bool>? onFocusModeChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => ReaderDisplaySettingsSheet(
      focusMode: focusMode,
      onFocusModeChanged: onFocusModeChanged,
    ),
  );
}

class ReaderDisplaySettingsSheet extends StatefulWidget {
  const ReaderDisplaySettingsSheet({
    super.key,
    this.focusMode,
    this.onFocusModeChanged,
  });

  final bool? focusMode;
  final ValueChanged<bool>? onFocusModeChanged;

  @override
  State<ReaderDisplaySettingsSheet> createState() =>
      _ReaderDisplaySettingsSheetState();
}

class _ReaderDisplaySettingsSheetState
    extends State<ReaderDisplaySettingsSheet> {
  late bool _localFocusMode;

  @override
  void initState() {
    super.initState();
    _localFocusMode = widget.focusMode ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<MobileAppState>(
      builder: (ctx, state, _) {
        final settings = state.readerSettings;
        final liveTheme = resolveReaderOverlayTheme(ctx, settings.themeMode);
        final focusValue =
            widget.focusMode != null ? _localFocusMode : settings.focusMode;

        return Theme(
          data: liveTheme,
          child: Builder(
            builder: (themedCtx) {
              final palette = MobileAppPalette.of(themedCtx);
              return Material(
                color: palette.panel,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '页面阅读设置',
                        style: Theme.of(themedCtx).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        '页面主题',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: palette.inkSoft,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<ReaderThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ReaderThemeMode.paper,
                            label: Text('护眼'),
                          ),
                          ButtonSegment(
                            value: ReaderThemeMode.white,
                            label: Text('纯白'),
                          ),
                          ButtonSegment(
                            value: ReaderThemeMode.dark,
                            label: Text('深色'),
                          ),
                        ],
                        selected: {settings.themeMode},
                        onSelectionChanged: (sel) => state.updateReaderSettings(
                          settings.copyWith(themeMode: sel.first),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Text(
                            '字号 ${settings.fontSize.round()}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: palette.inkSoft,
                            ),
                          ),
                          Expanded(
                            child: Slider(
                              min: 14,
                              max: 24,
                              divisions: 10,
                              value: settings.fontSize,
                              onChanged: (v) => state.updateReaderSettings(
                                settings.copyWith(fontSize: v),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Text(
                            '行距 ${settings.lineHeight.toStringAsFixed(1)}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: palette.inkSoft,
                            ),
                          ),
                          Expanded(
                            child: Slider(
                              min: 1.3,
                              max: 2.2,
                              divisions: 9,
                              value: settings.lineHeight,
                              onChanged: (v) => state.updateReaderSettings(
                                settings.copyWith(
                                  lineHeight: double.parse(v.toStringAsFixed(1)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '字体风格',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: palette.inkSoft,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final f in ReaderFontStyle.values)
                            ChoiceChip(
                              label: Text(f.label),
                              selected: settings.fontStyle == f,
                              onSelected: (_) => state.updateReaderSettings(
                                settings.copyWith(fontStyle: f),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Divider(),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('点词离线查词'),
                        subtitle: const Text('关闭后可长按自由划词选择短语或句子'),
                        value: settings.lookupEnabled,
                        onChanged: (v) => state.updateReaderSettings(
                          settings.copyWith(lookupEnabled: v),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('段落双语对照'),
                        subtitle: const Text('显示已同步的电脑端段落译文'),
                        value: settings.bilingualMode,
                        onChanged: (v) => state.updateReaderSettings(
                          settings.copyWith(bilingualMode: v),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('跨文章生词标记'),
                        subtitle: const Text('正文用柔和虚线标出生词本中已收藏词'),
                        value: settings.highlightSavedWords,
                        onChanged: (v) => state.updateReaderSettings(
                          settings.copyWith(highlightSavedWords: v),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('专注模式'),
                        subtitle: const Text('隐藏顶部栏与底栏，沉浸式长文阅读'),
                        value: focusValue,
                        onChanged: (v) {
                          if (widget.onFocusModeChanged != null) {
                            setState(() => _localFocusMode = v);
                            widget.onFocusModeChanged!(v);
                          } else {
                            state.updateReaderSettings(
                              settings.copyWith(focusMode: v),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
