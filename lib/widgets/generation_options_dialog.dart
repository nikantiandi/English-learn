import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../generation_models.dart';
import '../state/app_state.dart';
import '../theme.dart';

Future<GenerationOptions?> showGenerationOptionsDialog(
  BuildContext context, {
  required GenerationRequest request,
  GenerationOptions? initial,
}) {
  final app = context.read<AppState>();
  return showDialog<GenerationOptions>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.18),
    builder: (_) => _GenerationOptionsDialog(
      request: request,
      initial:
          initial ??
          GenerationOptions(
            skipTranslate: app.skipTranslate,
            withPhone: app.withPhone,
          ),
    ),
  );
}

class _GenerationOptionsDialog extends StatefulWidget {
  const _GenerationOptionsDialog({
    required this.request,
    required this.initial,
  });

  final GenerationRequest request;
  final GenerationOptions initial;

  @override
  State<_GenerationOptionsDialog> createState() =>
      _GenerationOptionsDialogState();
}

class _GenerationOptionsDialogState extends State<_GenerationOptionsDialog> {
  late final TextEditingController _startController;
  late final TextEditingController _endController;
  late bool _skipTranslate;
  late bool _withPhone;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startController = TextEditingController(
      text: widget.initial.startSeconds == null
          ? ''
          : formatGenerationClock(widget.initial.startSeconds!),
    );
    _endController = TextEditingController(
      text: widget.initial.endSeconds == null
          ? ''
          : formatGenerationClock(widget.initial.endSeconds!),
    );
    _skipTranslate = widget.initial.skipTranslate;
    _withPhone = widget.initial.withPhone;
  }

  @override
  void dispose() {
    _startController.dispose();
    _endController.dispose();
    super.dispose();
  }

  void _submit() {
    final start = parseGenerationTime(_startController.text);
    final end = parseGenerationTime(_endController.text);
    if ((_startController.text.trim().isNotEmpty && start == null) ||
        (_endController.text.trim().isNotEmpty && end == null)) {
      setState(() => _error = '时间格式不正确，请使用 mm:ss 或秒数。');
      return;
    }
    final effectiveStart = start ?? 0.0;
    if (end != null && end <= effectiveStart) {
      setState(() => _error = '结束时间必须晚于开始时间。');
      return;
    }
    final duration = widget.request.durationSeconds;
    if (duration != null && duration > 0) {
      if (effectiveStart >= duration) {
        setState(() => _error = '开始时间不能晚于或等于素材总时长。');
        return;
      }
      if (end != null && end > duration + 0.5) {
        setState(() => _error = '结束时间不能超过素材总时长。');
        return;
      }
    }
    Navigator.of(context).pop(
      GenerationOptions(
        skipTranslate: _skipTranslate,
        withPhone: _withPhone,
        startSeconds: start,
        endSeconds: end,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duration = widget.request.durationSeconds;
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.tune_rounded,
                    size: 20,
                    color: AppColors.greenDeep,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '生成设置',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 17),
                    color: AppColors.muted,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                widget.request.title?.trim().isNotEmpty == true
                    ? widget.request.title!
                    : widget.request.url,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: AppColors.inkSoft,
                ),
              ),
              if (duration != null && duration > 0) ...[
                const SizedBox(height: 2),
                Text(
                  '素材总时长 ${formatGenerationClock(duration)}',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
              const SizedBox(height: 18),
              const Text(
                '片段范围',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '留空表示生成完整材料。时间支持 mm:ss（如 05:30）或秒数。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _TimeField(
                      key: const ValueKey('generation-start-time'),
                      label: '开始时间',
                      hint: '00:00',
                      controller: _startController,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _TimeField(
                      key: const ValueKey('generation-end-time'),
                      label: '结束时间',
                      hint: '留空到结尾',
                      controller: _endController,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _OptionSwitchRow(
                title: '跳过翻译（只出英文）',
                subtitle: '不调用翻译接口，生成更快',
                value: _skipTranslate,
                onChanged: (value) => setState(() => _skipTranslate = value),
              ),
              const SizedBox(height: 6),
              _OptionSwitchRow(
                title: '同时生成手机版单页',
                subtitle: '单个 HTML 文件，内置音频',
                value: _withPhone,
                onChanged: (value) => setState(() => _withPhone = value),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const ValueKey('generation-options-confirm'),
                    onPressed: _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('开始生成'),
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

class _TimeField extends StatelessWidget {
  const _TimeField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
  });

  final String label;
  final String hint;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.muted),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          style: const TextStyle(fontSize: 13, color: AppColors.ink),
          decoration: InputDecoration(
            hintText: hint,
            isDense: true,
            filled: true,
            fillColor: AppColors.panelTint,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.border),
            ),
          ),
        ),
      ],
    );
  }
}

class _OptionSwitchRow extends StatelessWidget {
  const _OptionSwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.panelTint,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}
