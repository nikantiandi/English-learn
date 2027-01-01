import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import 'app_buttons.dart';

/// Reusable desktop confirmation dialog supporting normal and destructive actions.
class AppConfirmDialog extends StatelessWidget {
  const AppConfirmDialog({
    super.key,
    required this.title,
    this.message,
    this.content,
    this.confirmLabel = '确定',
    this.cancelLabel = '取消',
    this.danger = false,
    this.icon,
  });

  final String title;
  final String? message;
  final Widget? content;
  final String confirmLabel;
  final String cancelLabel;
  final bool danger;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: context.palette.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.dialog),
        side: BorderSide(color: context.palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: danger
                            ? context.palette.dangerSoft
                            : context.palette.greenSoft,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(
                          color: danger
                              ? context.palette.dangerBorder
                              : context.palette.greenBorder,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        icon,
                        size: 18,
                        color: danger ? context.palette.danger : context.palette.greenDeep,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                  ],
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title, style: AppTypography.sectionTitleFor(context.palette)),
                    ),
                  ),
                ],
              ),
              if (message != null && message!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  message!,
                  style: AppTypography.bodyFor(context.palette).copyWith(color: context.palette.inkSoft),
                ),
              ],
              if (content != null) ...[
                const SizedBox(height: AppSpacing.md),
                content!,
              ],
              const SizedBox(height: AppSpacing.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton(
                    label: cancelLabel,
                    variant: AppButtonVariant.secondary,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppButton(
                    label: confirmLabel,
                    variant: danger
                        ? AppButtonVariant.danger
                        : AppButtonVariant.primary,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows an [AppConfirmDialog] and returns `true` if confirmed, `false` if cancelled,
/// or `null` if dismissed via barrier or Escape.
Future<bool?> showAppConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  Widget? content,
  String confirmLabel = '确定',
  String cancelLabel = '取消',
  bool danger = false,
  IconData? icon,
  bool barrierDismissible = true,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: context.palette.dialogBarrier,
    builder: (context) => AppConfirmDialog(
      title: title,
      message: message,
      content: content,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      danger: danger,
      icon: icon,
    ),
  );
}

/// Physical keycap badge with subtle bottom thickness edge.
class AppKeyCap extends StatelessWidget {
  const AppKeyCap(this.label, {super.key, this.fontSize = 11});

  final String label;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 24),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(AppRadii.xs),
        border: Border(
          top: BorderSide(color: context.palette.borderStrong, width: 1),
          left: BorderSide(color: context.palette.borderStrong, width: 1),
          right: BorderSide(color: context.palette.borderStrong, width: 1),
          bottom: BorderSide(color: context.palette.borderStrong, width: 2.2),
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          fontFamily: 'Consolas',
          height: 1.1,
          color: context.palette.ink,
        ),
      ),
    );
  }
}
