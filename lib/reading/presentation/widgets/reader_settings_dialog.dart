import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../reader_colors.dart';

/// 页面阅读设置：字号、阅读宽度、行距、字体、主题等，修改后实时生效。
class ReaderSettingsDialog extends StatefulWidget {
  const ReaderSettingsDialog({
    super.key,
    required this.settings,
    required this.onChanged,
  });

  final ReadingSettings settings;

  /// 每次修改后立即回调，使阅读界面实时变化。
  final ValueChanged<ReadingSettings> onChanged;

  @override
  State<ReaderSettingsDialog> createState() => _ReaderSettingsDialogState();
}

class _ReaderSettingsDialogState extends State<ReaderSettingsDialog> {
  static const _widthOptions = [
    (width: 640.0, label: '窄'),
    (width: 760.0, label: '中'),
    (width: 920.0, label: '宽'),
  ];

  late ReadingSettings _settings = widget.settings;

  void _update(ReadingSettings next) {
    setState(() => _settings = next);
    widget.onChanged(next);
  }

  Widget _label(String text, ReaderColors colors) =>
      Text(text, style: TextStyle(fontSize: 12, color: colors.secondary));

  @override
  Widget build(BuildContext context) {
    final colors = ReaderColors.fromTheme(_settings.pageTheme);
    return Theme(
      data: readingDialogTheme(colors),
      child: AlertDialog(
        alignment: Alignment.centerRight,
        backgroundColor: colors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.border),
        ),
        title: const Text('页面阅读设置'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _label('字号 · ${_settings.fontSize.round()}', colors),
                Slider(
                  value: _settings.fontSize.clamp(13.0, 24.0),
                  min: 13,
                  max: 24,
                  divisions: 11,
                  label: _settings.fontSize.round().toString(),
                  onChanged: (value) => _update(
                    _settings.copyWith(fontSize: value.roundToDouble()),
                  ),
                ),
                const SizedBox(height: 4),
                _label('阅读宽度', colors),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final entry in _widthOptions)
                      ChoiceChip(
                        label: Text(
                          entry.label,
                          style: TextStyle(
                            color:
                                (_settings.contentWidth - entry.width).abs() < 1
                                ? colors.accent
                                : colors.text,
                          ),
                        ),
                        selected:
                            (_settings.contentWidth - entry.width).abs() < 1,
                        onSelected: (_) => _update(
                          _settings.copyWith(contentWidth: entry.width),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                _label('行距 · ${_settings.lineHeight.toStringAsFixed(1)}', colors),
                Slider(
                  value: _settings.lineHeight,
                  min: 1.3,
                  max: 2.4,
                  divisions: 11,
                  label: _settings.lineHeight.toStringAsFixed(1),
                  onChanged: (value) =>
                      _update(_settings.copyWith(lineHeight: value)),
                ),
                const SizedBox(height: 8),
                _label('字体', colors),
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
                        onSelected: (_) =>
                            _update(_settings.copyWith(font: font)),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                _label('页面主题', colors),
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
                        onSelected: (_) =>
                            _update(_settings.copyWith(pageTheme: theme)),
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
                  onChanged: (value) => _update(
                    _settings.copyWith(highlightSavedWords: value),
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
                  onChanged: (value) =>
                      _update(_settings.copyWith(bilingualMode: value)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('专注模式', style: TextStyle(color: colors.text)),
                  subtitle: Text(
                    '隐藏工具栏与段落操作，保持舒适阅读宽度',
                    style: TextStyle(color: colors.muted),
                  ),
                  value: _settings.focusMode,
                  onChanged: (value) =>
                      _update(_settings.copyWith(focusMode: value)),
                ),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('完成'),
          ),
        ],
      ),
    );
  }
}
