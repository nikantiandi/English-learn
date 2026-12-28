import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/ai_provider_probe.dart';
import '../services/app_http_client.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import 'ai_provider_key_panel.dart';
import 'settings_card.dart';
import 'ui_primitives.dart';

Future<void> showAiProviderManager(BuildContext context, {AiProviderProbe? probe}) {
  return showDialog<void>(
    context: context,
    barrierColor: context.palette.dialogBarrier,
    builder: (_) => _ProviderManagerDialog(probe: probe),
  );
}

/// 打开翻译服务表单；不传 [provider] 时为添加模式。
Future<void> showAiProviderEditor(
  BuildContext context, {
  AiProvider? provider,
  AiProviderProbe? probe,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: context.palette.dialogBarrier,
    builder: (_) => _ProviderEditorDialog(provider: provider, probe: probe),
  );
}

class _ProviderManagerDialog extends StatefulWidget {
  const _ProviderManagerDialog({this.probe});

  final AiProviderProbe? probe;

  @override
  State<_ProviderManagerDialog> createState() => _ProviderManagerDialogState();
}

class _ProviderManagerDialogState extends State<_ProviderManagerDialog> {
  String? _actionError;
  bool _saving = false;
  String? _activatingId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = context.read<AppState>();
      if (app.aiModels == null && !app.aiModelsLoading) {
        app.reloadAiModels();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final models = app.aiModels;
    final providers = models?.providers ?? const <AiProvider>[];
    final screen = MediaQuery.sizeOf(context);

    return Dialog(
      backgroundColor: context.palette.panel,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: context.palette.border),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 620,
          maxHeight: (screen.height - 80)
              .clamp(math.min(420.0, math.max(160.0, screen.height - 80.0)), 760.0)
              .toDouble(),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(context),
            Divider(height: 1, color: context.palette.cardBorder),
            if (_actionError != null)
              Container(
                margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: context.palette.dangerSoft,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: context.palette.dangerBorder),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 15,
                      color: context.palette.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _actionError!,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.45,
                          color: context.palette.danger,
                        ),
                      ),
                    ),
                    AppIconButton(
                      icon: Icons.close,
                      tooltip: '关闭提示',
                      size: 32,
                      iconSize: 15,
                      iconColor: context.palette.danger,
                      onPressed: () => setState(() => _actionError = null),
                    ),
                  ],
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
                child: _body(context, app, providers),
              ),
            ),
            Divider(height: 1, color: context.palette.cardBorder),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
              child: Row(
                children: [
                  Text(
                    '${providers.length} 个服务',
                    style: TextStyle(
                      fontSize: 12,
                      color: context.palette.muted,
                    ),
                  ),
                  const Spacer(),
                  AppButton(
                    label: '添加服务',
                    icon: Icons.add,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.compact,
                    onPressed: _saving ? null : () => _openEditor(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 10, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: context.palette.greenSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.hub_outlined,
              size: 15,
              color: context.palette.greenDeep,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '翻译服务',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: context.palette.ink,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  '管理 OpenAI 兼容接口；密钥保存在 Windows 安全存储，不写入 config.json，也不会回显。',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: context.palette.muted,
                  ),
                ),
              ],
            ),
          ),
          AppIconButton(
            icon: Icons.close,
            tooltip: '关闭',
            size: 34,
            iconSize: 17,
            iconColor: context.palette.muted,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AppState app, List<AiProvider> providers) {
    if (app.aiModelsError != null && app.aiModels == null) {
      return _errorState(context, app);
    }
    if (app.aiModels == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 1.6),
          ),
        ),
      );
    }
    if (providers.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
        decoration: BoxDecoration(
          color: context.palette.logBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.palette.border),
        ),
        child: Column(
          children: [
            Icon(Icons.cloud_off_outlined, size: 24, color: context.palette.muted),
            SizedBox(height: 8),
            Text(
              '还没有翻译服务',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: context.palette.inkSoft,
              ),
            ),
            SizedBox(height: 4),
            Text(
              '添加一个 OpenAI 兼容接口后，生成时就能自动翻译字幕。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.6,
                color: context.palette.muted,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < providers.length; i++) ...[
          _providerCard(context, app, providers[i], providers.length),
          if (i != providers.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _errorState(BuildContext context, AppState app) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.palette.dangerSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.dangerBorder),
      ),
      child: Column(
        children: [
          Icon(Icons.error_outline, size: 22, color: context.palette.danger),
          const SizedBox(height: 8),
          Text(
            '读取模型配置失败：${ellipsize(app.aiModelsError ?? '', 160)}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.6,
              color: context.palette.danger,
            ),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: '重新读取',
            variant: AppButtonVariant.danger,
            size: AppButtonSize.compact,
            onPressed: app.reloadAiModels,
          ),
        ],
      ),
    );
  }

  Widget _providerCard(
    BuildContext context,
    AppState app,
    AiProvider provider,
    int total,
  ) {
    final active = provider.id == app.aiModels?.activeProvider?.id;
    final canDelete = !active && total > 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
      decoration: BoxDecoration(
        color: active ? context.palette.greenSoft : context.palette.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active ? context.palette.greenBorder : context.palette.cardBorder,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: active ? context.palette.greenSoft : context.palette.panelTint,
              borderRadius: BorderRadius.circular(7),
            ),
            alignment: Alignment.center,
            child: Icon(
              provider.isLocal ? Icons.dns_outlined : Icons.cloud_outlined,
              size: 14,
              color: active ? context.palette.greenDeep : context.palette.inkSoft,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        provider.name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: context.palette.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (active) ...[
                      const SizedBox(width: 7),
                      const StatusPill('当前'),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${provider.model} · ${provider.baseUrl}',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.palette.muted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  provider.hasKey
                      ? '密钥已配置'
                      : provider.isLocal
                      ? '本地服务 · 无需密钥'
                      : '未配置密钥',
                  style: TextStyle(
                    fontSize: 12,
                    color: provider.hasKey || provider.isLocal
                        ? context.palette.muted
                        : context.palette.danger,
                  ),
                ),
              ],
            ),
          ),
          if (!active)
            AppButton(
              label: '设为当前',
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.compact,
              foregroundColor: context.palette.greenDeep,
              loading: _saving && _activatingId == provider.id,
              onPressed: _saving ? null : () => _activate(context, provider),
            ),
          AppIconButton(
            icon: Icons.edit_outlined,
            tooltip: '编辑',
            size: 34,
            iconSize: 16,
            iconColor: context.palette.inkSoft,
            onPressed: _saving ? null : () => _openEditor(context, provider),
          ),
          AppIconButton(
            icon: Icons.delete_outline,
            tooltip: active
                ? '当前服务不能删除'
                : total <= 1
                ? '至少保留一个服务'
                : '删除',
            size: 34,
            iconSize: 16,
            danger: true,
            onPressed: (canDelete && !_saving)
                ? () => _delete(context, provider)
                : null,
          ),
        ],
      ),
    );
  }

  Future<void> _activate(BuildContext context, AiProvider provider) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _activatingId = provider.id;
    });
    try {
      final error = await context.read<AppState>().setActiveAiProvider(
        provider.id,
      );
      if (!mounted || error == null) return;
      _showSnack(this.context, error);
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _activatingId = null;
        });
      }
    }
  }

  Future<void> _delete(BuildContext context, AiProvider provider) async {
    if (_saving) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除翻译服务？',
      message: '会移除「${provider.name}」的配置，并清除保存在 Windows 安全存储中的对应密钥。',
      confirmLabel: '删除',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.delete_outline,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      final error = await this.context.read<AppState>().deleteAiProvider(
        provider.id,
      );
      if (!mounted || error == null) return;
      _showSnack(this.context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openEditor(BuildContext context, [AiProvider? provider]) {
    return showAiProviderEditor(
      context,
      provider: provider,
      probe: widget.probe,
    );
  }

  void _showSnack(BuildContext context, String message) {
    if (!mounted) return;
    setState(() {
      _actionError = '操作失败：${ellipsize(message, 140)}';
    });
  }
}

class _ProviderEditorDialog extends StatefulWidget {
  const _ProviderEditorDialog({this.provider, this.probe});

  final AiProvider? provider;
  final AiProviderProbe? probe;

  @override
  State<_ProviderEditorDialog> createState() => _ProviderEditorDialogState();
}

class _ProviderEditorDialogState extends State<_ProviderEditorDialog> {
  late final TextEditingController _name;
  late final TextEditingController _baseUrl;
  late final TextEditingController _model;
  final TextEditingController _apiKey = TextEditingController();

  bool _saving = false;
  bool _revealKey = false;
  bool _testing = false;
  bool _loadingModels = false;
  String? _error;
  String? _probeMessage;
  bool _probeOk = true;

  bool get _isNew => widget.provider == null;

  bool get _busy => _saving || _testing || _loadingModels;

  @override
  void initState() {
    super.initState();
    final provider = widget.provider;
    _name = TextEditingController(text: provider?.name ?? '');
    _baseUrl = TextEditingController(text: provider?.baseUrl ?? '');
    _model = TextEditingController(text: provider?.model ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _baseUrl.dispose();
    _model.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: context.palette.panel,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: context.palette.border),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: (screen.height - 80)
              .clamp(
                math.min(420.0, math.max(160.0, screen.height - 80.0)),
                720.0,
              )
              .toDouble(),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isNew ? '添加翻译服务' : '编辑翻译服务',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: context.palette.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '任何兼容 OpenAI /chat/completions 的服务都可以接入；粘贴 API Key 后可直接测试。',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: context.palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppIconButton(
                    icon: Icons.close,
                    tooltip: '关闭',
                    size: 34,
                    iconSize: 17,
                    iconColor: context.palette.muted,
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: context.palette.cardBorder),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isNew) ...[
                      const _FieldLabel('快速填充'),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          for (final preset in _providerPresets)
                            _PresetChip(
                              preset: preset,
                              selected:
                                  _name.text.trim() == preset.name &&
                                  _baseUrl.text.trim() == preset.baseUrl,
                              onTap: () => _applyPreset(preset),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                    const _FieldLabel('服务名称'),
                    const SizedBox(height: 6),
                    _field(
                      fieldKey: const ValueKey('provider-name-field'),
                      controller: _name,
                      hint: '例如 DeepSeek',
                      onChanged: _handleIdentityFieldChanged,
                    ),
                    const SizedBox(height: 13),
                    const _FieldLabel('接口地址'),
                    const SizedBox(height: 6),
                    _field(
                      fieldKey: const ValueKey('provider-base-field'),
                      controller: _baseUrl,
                      hint: 'https://api.deepseek.com',
                      onChanged: _handleIdentityFieldChanged,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '程序会在这个地址后追加 /chat/completions。',
                      style: TextStyle(fontSize: 12, color: context.palette.muted),
                    ),
                    const SizedBox(height: 13),
                    Row(
                      children: [
                        const _FieldLabel('模型名'),
                        const Spacer(),
                        AppButton(
                          key: const ValueKey('provider-models-button'),
                          label: _loadingModels ? '读取中…' : '获取模型',
                          icon: Icons.format_list_bulleted,
                          variant: AppButtonVariant.ghost,
                          size: AppButtonSize.compact,
                          foregroundColor: context.palette.greenDeep,
                          loading: _loadingModels,
                          onPressed: _busy ? null : _fetchModels,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _field(
                      fieldKey: const ValueKey('provider-model-field'),
                      controller: _model,
                      hint: '例如 deepseek-chat，或点击「获取模型」',
                      onChanged: _clearError,
                    ),
                    const SizedBox(height: 13),
                    const _FieldLabel('API Key'),
                    const SizedBox(height: 6),
                    _apiKeyField(),
                    const SizedBox(height: 4),
                    Text(
                      widget.provider?.hasKey == true
                          ? '密钥已保存在 Windows 安全存储；留空不会覆盖原值。'
                          : '密钥保存在 Windows 安全存储，不写入 config.json，也不会回显。',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: context.palette.dangerSoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: context.palette.danger,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: context.palette.cardBorder),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_probeMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            _probeOk
                                ? Icons.check_circle_outline
                                : Icons.error_outline,
                            size: 13,
                            color: _probeOk
                                ? context.palette.greenDeep
                                : context.palette.danger,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _probeMessage!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.5,
                                color: _probeOk
                                    ? context.palette.muted
                                    : context.palette.danger,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      AppButton(
                        key: const ValueKey('provider-probe-button'),
                        label: _testing ? '测试中…' : '测试连接',
                        icon: Icons.wifi_tethering,
                        variant: AppButtonVariant.ghost,
                        size: AppButtonSize.compact,
                        foregroundColor: context.palette.greenDeep,
                        loading: _testing,
                        onPressed: _busy ? null : _testConnection,
                      ),
                      const Spacer(),
                      AppButton(
                        label: '取消',
                        variant: AppButtonVariant.ghost,
                        size: AppButtonSize.compact,
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 8),
                      AppButton(
                        label: _saving ? '保存中…' : '保存',
                        variant: AppButtonVariant.primary,
                        size: AppButtonSize.compact,
                        loading: _saving,
                        onPressed: _saving ? null : _save,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String hint,
    required VoidCallback onChanged,
    Key? fieldKey,
    bool obscure = false,
  }) {
    return TextField(
      key: fieldKey,
      controller: controller,
      obscureText: obscure,
      enableSuggestions: !obscure,
      autocorrect: !obscure,
      onChanged: (_) => onChanged(),
      style: TextStyle(fontSize: 13, color: context.palette.ink),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: context.palette.panel,
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12.5, color: context.palette.muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: context.palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: context.palette.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: context.palette.focusRing, width: 1.8),
        ),
      ),
    );
  }

  Widget _apiKeyField() {
    return TextField(
      key: const ValueKey('provider-key-field'),
      controller: _apiKey,
      obscureText: !_revealKey,
      enableSuggestions: false,
      autocorrect: false,
      onChanged: (_) => _clearError(),
      style: TextStyle(fontSize: 13, color: context.palette.ink),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: context.palette.panel,
        hintText: widget.provider?.hasKey == true
            ? '已配置，留空保持不变'
            : '粘贴 API Key，本地服务可留空',
        hintStyle: TextStyle(fontSize: 12.5, color: context.palette.muted),
        contentPadding: const EdgeInsets.fromLTRB(12, 11, 4, 11),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 0,
          minHeight: 0,
        ),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIconButton(
              key: const ValueKey('provider-key-visibility'),
              icon: _revealKey
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              tooltip: _revealKey ? '隐藏密钥' : '显示密钥',
              size: 32,
              iconSize: 15,
              iconColor: context.palette.muted,
              onPressed: () => setState(() => _revealKey = !_revealKey),
            ),
            AppIconButton(
              key: const ValueKey('provider-key-paste'),
              icon: Icons.content_paste,
              tooltip: '从剪贴板粘贴',
              size: 32,
              iconSize: 15,
              iconColor: context.palette.muted,
              onPressed: _pasteKey,
            ),
          ],
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: context.palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: context.palette.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: context.palette.focusRing, width: 1.8),
        ),
      ),
    );
  }

  void _applyPreset(_ProviderPreset preset) {
    setState(() {
      _name.text = preset.name;
      _baseUrl.text = preset.baseUrl;
      _model.text = preset.model;
      _error = null;
      _probeMessage = null;
      _probeOk = true;
    });
  }

  void _handleIdentityFieldChanged() {
    setState(() {
      _error = null;
      _probeMessage = null;
      _probeOk = true;
    });
  }

  void _clearError() {
    if (_error == null && _probeMessage == null) return;
    setState(() {
      _error = null;
      _probeMessage = null;
      _probeOk = true;
    });
  }

  void _setProbe(String message, {required bool ok}) {
    if (!mounted) return;
    setState(() {
      _probeMessage = message;
      _probeOk = ok;
    });
  }

  Future<String?> _resolveKey() async {
    final typed = _apiKey.text.trim();
    if (typed.isNotEmpty) return typed;
    final provider = widget.provider;
    if (provider == null || !provider.hasKey) return null;
    return context.read<AppState>().readAiProviderKey(provider.id);
  }

  bool _isLocalBase(String baseUrl) {
    final host = Uri.tryParse(baseUrl)?.host ?? '';
    return isLocalHostName(host);
  }

  Future<void> _pasteKey() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      _setProbe('剪贴板里没有可粘贴的文本。', ok: false);
      return;
    }
    _apiKey.text = text;
    setState(() {
      _revealKey = false;
      _error = null;
      _probeMessage = null;
    });
  }

  Future<void> _testConnection() async {
    if (_testing) return;
    final baseUrl = _baseUrl.text.trim();
    final model = _model.text.trim();
    if (baseUrl.isEmpty) {
      _setProbe('请先填写接口地址。', ok: false);
      return;
    }
    if (model.isEmpty) {
      _setProbe('请先填写模型名，或点击「获取模型」选择。', ok: false);
      return;
    }
    final key = await _resolveKey();
    if (!mounted) return;
    if (!_isLocalBase(baseUrl) && (key == null || key.isEmpty)) {
      _setProbe('非本机服务需要先填写 API Key。', ok: false);
      return;
    }
    setState(() {
      _testing = true;
      _probeMessage = '正在发送一条测试消息…';
      _probeOk = true;
    });
    try {
      final probe = widget.probe ?? buildAiProviderProbe(context);
      final result = await probe.testChat(
        baseUrl: baseUrl,
        model: model,
        apiKey: key,
      );
      if (!mounted) return;
      setState(() {
        _testing = false;
        _probeMessage = '连接正常 · ${result.latencyLabel} · $model';
        _probeOk = true;
      });
    } on AiProbeException catch (error) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _probeMessage = '连接失败：${error.message}';
        _probeOk = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _probeMessage = '连接失败：$error';
        _probeOk = false;
      });
    }
  }

  Future<void> _fetchModels() async {
    if (_loadingModels) return;
    final baseUrl = _baseUrl.text.trim();
    if (baseUrl.isEmpty) {
      _setProbe('请先填写接口地址。', ok: false);
      return;
    }
    final key = await _resolveKey();
    if (!mounted) return;
    if (!_isLocalBase(baseUrl) && (key == null || key.isEmpty)) {
      _setProbe('非本机服务需要先填写 API Key。', ok: false);
      return;
    }
    setState(() {
      _loadingModels = true;
      _probeMessage = '正在向服务端读取模型列表…';
      _probeOk = true;
    });
    List<String> models;
    try {
      final probe = widget.probe ?? buildAiProviderProbe(context);
      models = await probe.fetchModels(baseUrl: baseUrl, apiKey: key);
    } on AiProbeException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingModels = false;
        _probeMessage = error.modelsUnsupported
            ? '这个服务不提供模型列表，请直接手动填写模型名。'
            : '读取模型失败：${error.message}';
        _probeOk = false;
      });
      return;
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingModels = false;
        _probeMessage = '读取模型失败：$error';
        _probeOk = false;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _loadingModels = false;
      _probeMessage = models.isEmpty
          ? '服务没有返回可用模型，请手动填写模型名。'
          : '读取到 ${models.length} 个模型。';
      _probeOk = models.isNotEmpty;
    });
    if (models.isEmpty) return;
    final picked = await showAiModelPicker(
      context,
      models: models,
      current: _model.text.trim(),
      providerName: _name.text.trim(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _model.text = picked;
      _probeMessage = '已填入模型 $picked，保存后生效。';
      _probeOk = true;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await context.read<AppState>().saveAiProvider(
      AiProviderDraft(
        id: widget.provider?.id,
        name: _name.text,
        baseUrl: _baseUrl.text,
        model: _model.text,
        apiKey: _apiKey.text.trim().isEmpty ? null : _apiKey.text,
      ),
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop();
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: context.palette.inkSoft,
      ),
    );
  }
}

class _ProviderPreset {
  const _ProviderPreset(this.name, this.baseUrl, this.model, [this.hint = '']);

  final String name;
  final String baseUrl;
  final String model;
  final String hint;
}

/// 常见服务预设：只填接口地址，模型可以由「获取模型」从服务端读取。
const _providerPresets = [
  _ProviderPreset(
    '智谱 GLM',
    'https://open.bigmodel.cn/api/paas/v4',
    '',
    'GLM 系列，点击「获取模型」读取可用模型',
  ),
  _ProviderPreset(
    'DeepSeek',
    'https://api.deepseek.com',
    'deepseek-chat',
    '深度求索官方 API',
  ),
  _ProviderPreset(
    'Kimi',
    'https://api.moonshot.cn/v1',
    '',
    'Moonshot 开放平台，模型名从列表中选择',
  ),
  _ProviderPreset(
    '通义千问',
    'https://dashscope.aliyuncs.com/compatible-mode/v1',
    '',
    'DashScope 的 OpenAI 兼容模式',
  ),
  _ProviderPreset(
    'OpenAI',
    'https://api.openai.com/v1',
    'gpt-4o-mini',
    'OpenAI 官方 API',
  ),
  _ProviderPreset(
    'OpenRouter',
    'https://openrouter.ai/api/v1',
    '',
    '一个密钥访问多家模型',
  ),
  _ProviderPreset(
    '硅基流动',
    'https://api.siliconflow.cn/v1',
    '',
    '国内聚合服务，支持多家开源模型',
  ),
  _ProviderPreset(
    'Ollama',
    'http://localhost:11434/v1',
    'qwen2.5:7b',
    '本机运行，无需 API Key',
  ),
  _ProviderPreset(
    'LM Studio',
    'http://localhost:1234/v1',
    'local-model',
    '本机运行，无需 API Key',
  ),
];

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final _ProviderPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppChoiceChip(
      label: preset.name,
      selected: selected,
      onTap: onTap,
      compact: true,
      showDot: false,
      tooltip: preset.hint.isEmpty ? null : preset.hint,
    );
  }
}
