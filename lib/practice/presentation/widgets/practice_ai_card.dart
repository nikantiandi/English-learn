import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../state/app_state.dart';
import '../../../theme.dart';
import '../../domain/models.dart';

class PracticeAiCard extends StatelessWidget {
  const PracticeAiCard({
    super.key,
    required this.questionKey,
    required this.actionLabel,
    required this.isLoading,
    required this.record,
    required this.error,
    required this.onRequest,
    required this.onRefresh,
    this.streamingText,
    this.maxScore,
    this.unitId,
    this.onAdoptScore,
    this.showTextOnlyVisualNotice = false,
  });

  final String questionKey;
  final String actionLabel;
  final bool isLoading;
  final AiExplanationRecord? record;
  final ({String message, bool isConfigMissing})? error;
  final VoidCallback onRequest;
  final VoidCallback onRefresh;
  final String? streamingText;
  final double? maxScore;
  final String? unitId;
  final ValueChanged<double>? onAdoptScore;
  final bool showTextOnlyVisualNotice;

  @override
  Widget build(BuildContext context) {
    final hasRecord = record != null;
    final activeStream =
        isLoading && streamingText != null && streamingText!.trim().isNotEmpty
        ? streamingText!
        : null;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 15,
                color: AppColors.greenDeep,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isLoading
                      ? 'AI 正在生成…'
                      : hasRecord
                      ? 'AI 辅助解析（${record!.modelName}）'
                      : 'AI 辅助',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (isLoading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (hasRecord)
                TextButton.icon(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh, size: 14),
                  label: const Text('重新生成'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.greenDeep,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: const Size(0, 28),
                    textStyle: const TextStyle(fontSize: 11.5),
                  ),
                )
              else
                FilledButton.icon(
                  onPressed: onRequest,
                  icon: const Icon(Icons.auto_awesome, size: 14),
                  label: Text(actionLabel),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.onAccent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    minimumSize: const Size(0, 30),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: const TextStyle(fontSize: 11.5),
                  ),
                ),
            ],
          ),
          if (showTextOnlyVisualNotice) ...[
            const SizedBox(height: 6),
            Text(
              '注：当前以纯文本指令批改（未附原图视觉识别），如需对照原图立意可点击上方「打开逐年解析 PDF」。',
              style: TextStyle(
                fontSize: 11,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.dangerSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    error!.message,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: AppColors.danger,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: hasRecord ? onRefresh : onRequest,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          minimumSize: const Size(0, 28),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        child: const Text('重试', style: TextStyle(fontSize: 11.5)),
                      ),
                      if (error!.isConfigMissing)
                        FilledButton(
                          onPressed: () {
                            final app = _tryReadAppState(context);
                            app?.openAiModelSettings(addProvider: true);
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: AppColors.onAccent,
                            minimumSize: const Size(0, 28),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            textStyle: const TextStyle(fontSize: 11.5),
                          ),
                          child: const Text('前往模型设置'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (activeStream != null) ...[
            const SizedBox(height: 8),
            _PracticeMarkdownText(
              markdown: activeStream,
              baseStyle: TextStyle(
                fontSize: 12.5,
                height: 1.65,
                color: AppColors.ink,
              ),
            ),
          ] else if (hasRecord) ...[
            if (record!.suggestedScore != null && onAdoptScore != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.greenSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Text(
                      'AI 建议得分：${record!.suggestedScore!.toStringAsFixed(1)}'
                      '${maxScore != null ? ' / ${maxScore!.toStringAsFixed(0)}' : ''}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.greenDeep,
                      ),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => onAdoptScore!(record!.suggestedScore!),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.green,
                        foregroundColor: AppColors.onAccent,
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                        textStyle: const TextStyle(fontSize: 11.5),
                      ),
                      child: const Text('采纳建议分'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            _PracticeMarkdownText(
              markdown: record!.contentMarkdown,
              baseStyle: TextStyle(
                fontSize: 12.5,
                height: 1.65,
                color: AppColors.ink,
              ),
            ),
          ],
        ],
      ),
    );
  }

  AppState? _tryReadAppState(BuildContext context) {
    try {
      return context.read<AppState>();
    } catch (_) {
      return null;
    }
  }
}

class _PracticeMarkdownText extends StatelessWidget {
  const _PracticeMarkdownText({
    required this.markdown,
    required this.baseStyle,
  });

  final String markdown;
  final TextStyle baseStyle;

  static final RegExp _headingPattern = RegExp(r'^\s{0,3}(#{1,4})\s+(.*)$');
  static final RegExp _bulletPattern = RegExp(r'^\s*[-*•]\s+(.*)$');
  static final RegExp _inlinePattern = RegExp(
    r'\*\*([^*]+)\*\*|\*([^*]+)\*|`([^`]+)`',
  );

  @override
  Widget build(BuildContext context) {
    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    final spans = <InlineSpan>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (i > 0) {
        spans.add(const TextSpan(text: '\n'));
      }
      final headingMatch = _headingPattern.firstMatch(line);
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final text = headingMatch.group(2)!.trim();
        final headingStyle = baseStyle.copyWith(
          fontSize: (baseStyle.fontSize ?? 12.5) + (level <= 2 ? 1.5 : 0.5),
          fontWeight: FontWeight.w700,
          color: AppColors.greenDeep,
        );
        spans.addAll(_parseInline(text, headingStyle));
        continue;
      }
      final bulletMatch = _bulletPattern.firstMatch(line);
      if (bulletMatch != null) {
        spans.add(
          TextSpan(
            text: '• ',
            style: baseStyle.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.greenDeep,
            ),
          ),
        );
        spans.addAll(_parseInline(bulletMatch.group(1)!, baseStyle));
        continue;
      }
      spans.addAll(_parseInline(line, baseStyle));
    }
    return SelectableText.rich(TextSpan(style: baseStyle, children: spans));
  }

  List<InlineSpan> _parseInline(String text, TextStyle style) {
    if (text.isEmpty) return const [];
    final result = <InlineSpan>[];
    var cursor = 0;
    for (final match in _inlinePattern.allMatches(text)) {
      if (match.start > cursor) {
        result.add(TextSpan(text: text.substring(cursor, match.start), style: style));
      }
      final bold = match.group(1);
      final italic = match.group(2);
      final code = match.group(3);
      if (bold != null) {
        result.add(
          TextSpan(
            text: bold,
            style: style.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (italic != null) {
        result.add(
          TextSpan(
            text: italic,
            style: style.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (code != null) {
        result.add(
          TextSpan(
            text: code,
            style: style.copyWith(
              fontFamily: 'Consolas',
              fontSize: (style.fontSize ?? 12.5) * 0.92,
              backgroundColor: AppColors.panel,
            ),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      result.add(TextSpan(text: text.substring(cursor), style: style));
    }
    return result;
  }
}
