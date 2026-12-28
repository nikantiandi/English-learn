import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../state/app_state.dart';
import '../../../theme.dart';
import '../../../widgets/ui_primitives.dart';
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
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 15,
                color: context.palette.greenDeep,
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
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: context.palette.ink,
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
                AppButton(
                  label: '重新生成',
                  icon: Icons.refresh,
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.compact,
                  foregroundColor: context.palette.greenDeep,
                  onPressed: onRefresh,
                )
              else
                AppButton(
                  label: actionLabel,
                  icon: Icons.auto_awesome,
                  variant: AppButtonVariant.primary,
                  size: AppButtonSize.compact,
                  onPressed: onRequest,
                ),
            ],
          ),
          if (showTextOnlyVisualNotice) ...[
            const SizedBox(height: 6),
            Text(
              '注：当前以纯文本指令批改（未附原图视觉识别），如需对照原图立意可点击上方「打开逐年解析 PDF」。',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: context.palette.muted,
              ),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.palette.dangerSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    error!.message,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: context.palette.danger,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      AppButton(
                        label: '重试',
                        variant: AppButtonVariant.danger,
                        size: AppButtonSize.compact,
                        loading: isLoading,
                        onPressed: isLoading
                            ? null
                            : (hasRecord ? onRefresh : onRequest),
                      ),
                      if (error!.isConfigMissing)
                        AppButton(
                          label: '前往模型设置',
                          variant: AppButtonVariant.primary,
                          size: AppButtonSize.compact,
                          onPressed: () {
                            final app = _tryReadAppState(context);
                            app?.openAiModelSettings(addProvider: true);
                          },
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
                fontSize: 13.5,
                height: 1.65,
                color: context.palette.ink,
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
                  color: context.palette.greenSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'AI 建议得分：${record!.suggestedScore!.toStringAsFixed(1)}'
                      '${maxScore != null ? ' / ${maxScore!.toStringAsFixed(0)}' : ''}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: context.palette.greenDeep,
                      ),
                    ),
                    AppButton(
                      label: '采纳建议分',
                      variant: AppButtonVariant.primary,
                      size: AppButtonSize.compact,
                      backgroundColor: context.palette.green,
                      foregroundColor: context.palette.onAccent,
                      onPressed: () => onAdoptScore!(record!.suggestedScore!),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            _PracticeMarkdownText(
              markdown: record!.contentMarkdown,
              baseStyle: TextStyle(
                fontSize: 13.5,
                height: 1.65,
                color: context.palette.ink,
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
          fontSize: (baseStyle.fontSize ?? 13.5) + (level <= 2 ? 1.5 : 0.5),
          fontWeight: FontWeight.w700,
          color: context.palette.greenDeep,
        );
        spans.addAll(_parseInline(context, text, headingStyle));
        continue;
      }
      final bulletMatch = _bulletPattern.firstMatch(line);
      if (bulletMatch != null) {
        spans.add(
          TextSpan(
            text: '• ',
            style: baseStyle.copyWith(
              fontWeight: FontWeight.w700,
              color: context.palette.greenDeep,
            ),
          ),
        );
        spans.addAll(_parseInline(context, bulletMatch.group(1)!, baseStyle));
        continue;
      }
      spans.addAll(_parseInline(context, line, baseStyle));
    }
    return SelectableText.rich(TextSpan(style: baseStyle, children: spans));
  }

  List<InlineSpan> _parseInline(
    BuildContext context,
    String text,
    TextStyle style,
  ) {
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
              fontSize: (style.fontSize ?? 13.5) * 0.92,
              backgroundColor: context.palette.panel,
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
