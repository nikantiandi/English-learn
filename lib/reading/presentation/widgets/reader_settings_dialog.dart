import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../reader_colors.dart';

class ReaderSettingsDialog extends StatefulWidget {
  const ReaderSettingsDialog({super.key, required this.settings});

  final ReadingSettings settings;

  @override
  State<ReaderSettingsDialog> createState() => _ReaderSettingsDialogState();
}

class _ReaderSettingsDialogState extends State<ReaderSettingsDialog> {
  late ReadingSettings _settings = widget.settings;

  @override
  Widget build(BuildContext context) {
    final colors = ReaderColors.fromTheme(_settings.pageTheme);
    return Theme(
      data: readingDialogTheme(colors),
      child: AlertDialog(
        backgroundColor: colors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.border),
        ),
        title: const Text('阅读设置'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '行距 · ${_settings.lineHeight.toStringAsFixed(1)}',
                  style: TextStyle(fontSize: 12, color: colors.secondary),
                ),
                Slider(
                  value: _settings.lineHeight,
                  min: 1.3,
                  max: 2.4,
                  divisions: 11,
                  label: _settings.lineHeight.toStringAsFixed(1),
                  onChanged: (value) => setState(
                    () => _settings = _settings.copyWith(lineHeight: value),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '字体',
                  style: TextStyle(fontSize: 12, color: colors.secondary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final font in ReadingFont.values)
                      ChoiceChip(
                        label: Text(
                          font.label,
                          style: TextStyle(
                            color: _settings.font == font
                                ? colors.accent
                                : colors.text,
                          ),
                        ),
                        selected: _settings.font == font,
                        onSelected: (_) => setState(
                          () => _settings = _settings.copyWith(font: font),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '页面主题',
                  style: TextStyle(fontSize: 12, color: colors.secondary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final theme in ReadingPageTheme.values)
                      ChoiceChip(
                        label: Text(
                          theme.label,
                          style: TextStyle(
                            color: _settings.pageTheme == theme
                                ? colors.accent
                                : colors.text,
                          ),
                        ),
                        selected: _settings.pageTheme == theme,
                        onSelected: (_) => setState(
                          () =>
                              _settings = _settings.copyWith(pageTheme: theme),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('跨文章生词标记', style: TextStyle(color: colors.text)),
                  subtitle: Text(
                    '正文用柔和虚线标出已收藏词及其语境义',
                    style: TextStyle(color: colors.muted),
                  ),
                  value: _settings.highlightSavedWords,
                  onChanged: (value) => setState(
                    () => _settings = _settings.copyWith(
                      highlightSavedWords: value,
                    ),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('段落双语对照', style: TextStyle(color: colors.text)),
                  subtitle: Text(
                    '在英文段落下显示中文译文，并按可见区域按需翻译',
                    style: TextStyle(color: colors.muted),
                  ),
                  value: _settings.bilingualMode,
                  onChanged: (value) => setState(
                    () => _settings = _settings.copyWith(bilingualMode: value),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('专注模式', style: TextStyle(color: colors.text)),
                  subtitle: Text(
                    '隐藏工具栏与段落操作，保持舒适阅读宽度',
                    style: TextStyle(color: colors.muted),
                  ),
                  value: _settings.focusMode,
                  onChanged: (value) => setState(
                    () => _settings = _settings.copyWith(focusMode: value),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_settings),
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}
