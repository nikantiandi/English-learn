import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/ai_provider_probe.dart';
import '../services/app_http_client.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'settings/settings_common.dart';
import 'settings_card.dart';
import 'ui_primitives.dart';

/// 按当前代理设置构建探测器；没有注入代理工厂时退回系统默认网络。
AiProviderProbe buildAiProviderProbe(BuildContext context) {
  try {
    final factory = context.read<AppHttpClientFactory>();
    return AiProviderProbe(
      clientFactory: () =>
          factory.create(connectionTimeout: const Duration(seconds: 15)),
    );
  } catch (_) {
    return AiProviderProbe();
  }
}

/// 从服务端返回的模型列表中选择一个模型。
Future<String?> showAiModelPicker(
  BuildContext context, {
  required List<String> models,
  String? current,
  String? providerName,
}) {
  return showDialog<String>(
    context: context,
    barrierColor: context.palette.dialogBarrier,
    builder: (_) => _ModelPickerDialog(
      models: models,
      current: current,
      providerName: providerName,
    ),
  );
}

class _ModelPickerDialog extends StatefulWidget {
  const _ModelPickerDialog({
    required this.models,
    required this.current,
    this.providerName,
  });

  final List<String> models;
  final String? current;
  final String? providerName;

  @override
  State<_ModelPickerDialog> createState() => _ModelPickerDialogState();
}

class _ModelPickerDialogState extends State<_ModelPickerDialog> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<String> get _visible {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return widget.models;
    return widget.models
        .where((model) => model.toLowerCase().contains(query))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Dialog(
      backgroundColor: context.palette.panel,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '选择模型',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.palette.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.providerName == null
                              ? '${widget.models.length} 个可用模型'
                              : '${widget.providerName} · ${widget.models.length} 个可用模型',
                          style: settingsCaptionStyleOf(context),
                        ),
                      ],
                    ),
                  ),
                  AppIconButton(
                    icon: Icons.close,
                    tooltip: '关闭',
                    size: 34,
                    iconSize: 16,
                    color: context.palette.muted,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              child: AppSearchField(
                key: const ValueKey('ai-model-picker-search'),
                controller: _search,
                autofocus: true,
                hintText: '搜索模型名',
                onChanged: (value) => setState(() => _query = value),
                onClear: () => setState(() => _query = ''),
              ),
            ),
            Divider(height: 1, color: context.palette.cardBorder),
            Flexible(
              child: visible.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text('没有匹配的模型', style: settingsCaptionStyleOf(context)),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final model = visible[index];
                        final selected = model == widget.current;
                        return InkWell(
                          onTap: () => Navigator.of(context).pop(model),
                          hoverColor: context.palette.hover,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 9,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    model,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: selected
                                          ? context.palette.greenDeep
                                          : context.palette.ink,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (selected)
                                  Icon(
                                    Icons.check,
                                    size: 15,
                                    color: context.palette.greenDeep,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 嵌在「设置 → AI 模型」里的 API Key 与连通性面板。
///
/// 交互对齐常见 AI Agent 客户端：直接粘贴密钥、保存到系统安全存储、
/// 就地测试连接，并从服务端拉取可用模型列表。
class AiProviderKeyPanel extends StatefulWidget {
  const AiProviderKeyPanel({super.key, required this.provider, this.probe});

  final AiProvider provider;
  final AiProviderProbe? probe;

  @override
  State<AiProviderKeyPanel> createState() => _AiProviderKeyPanelState();
}

class _AiProviderKeyPanelState extends State<AiProviderKeyPanel> {
  final TextEditingController _key = TextEditingController();

  bool _editing = false;
  bool _reveal = false;
  bool _saving = false;
  bool _testing = false;
  bool _loadingModels = false;
  String? _message;
  bool _messageOk = true;

  @override
  void didUpdateWidget(covariant AiProviderKeyPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.provider.id != widget.provider.id) {
      _key.clear();
      _editing = false;
      _reveal = false;
      _saving = false;
      _testing = false;
      _loadingModels = false;
      _message = null;
      _messageOk = true;
    }
  }

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  bool get _hasKey => widget.provider.hasKey;

  @override
  Widget build(BuildContext context) {
    final provider = widget.provider;
    final showInput = _editing || !_hasKey;
    return Container(
      key: const ValueKey('ai-key-panel'),
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: BoxDecoration(
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.key_outlined, size: 14, color: context.palette.inkSoft),
                  const SizedBox(width: 7),
                  const SettingsFieldLabel('API Key'),
                  const SizedBox(width: 8),
                  _KeyStatePill(hasKey: _hasKey, isLocal: provider.isLocal),
                ],
              ),
              if (_hasKey && !_editing)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppButton(
                      key: const ValueKey('ai-key-replace'),
                      label: '更换',
                      variant: AppButtonVariant.ghost,
                      size: AppButtonSize.compact,
                      foregroundColor: context.palette.greenDeep,
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _editing = true;
                              _reveal = false;
                              _message = null;
                            }),
                    ),
                    const SizedBox(width: 2),
                    AppButton(
                      key: const ValueKey('ai-key-clear'),
                      label: '清除',
                      variant: AppButtonVariant.ghost,
                      size: AppButtonSize.compact,
                      foregroundColor: context.palette.danger,
                      onPressed: _busy ? null : _clear,
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (showInput) _inputArea() else _savedKeyRow(),
          if (showInput) ...[
            const SizedBox(height: 6),
            Text(
              '只写入 Windows 安全存储，不进入 config.json；保存后不会回显。',
              style: settingsCaptionStyleOf(context),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SmallAction(
                key: const ValueKey('ai-probe-button'),
                icon: Icons.wifi_tethering,
                label: _testing ? '测试中…' : '测试连接',
                loading: _testing,
                onTap: _busy ? null : _test,
              ),
              _SmallAction(
                key: const ValueKey('ai-models-button'),
                icon: Icons.format_list_bulleted,
                label: _loadingModels ? '读取中…' : '获取模型',
                loading: _loadingModels,
                onTap: _busy ? null : _loadModels,
              ),
            ],
          ),
          if (_message != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: (_testing || _loadingModels)
                    ? context.palette.panel
                    : (_messageOk ? context.palette.greenSoft : context.palette.dangerSoft),
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(
                  color: (_testing || _loadingModels)
                      ? context.palette.cardBorder
                      : (_messageOk
                            ? context.palette.greenBorder
                            : context.palette.dangerBorder),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_testing || _loadingModels)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: context.palette.greenDeep,
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 1.5),
                      child: Icon(
                        _messageOk
                            ? Icons.check_circle_outline
                            : Icons.error_outline,
                        size: 14,
                        color: _messageOk
                            ? context.palette.greenDeep
                            : context.palette.danger,
                      ),
                    ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      _message!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: (_testing || _loadingModels)
                            ? context.palette.inkSoft
                            : (_messageOk
                                  ? context.palette.greenDeep
                                  : context.palette.danger),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  bool get _busy => _saving || _testing || _loadingModels;

  TextStyle get _fieldStyle =>
      TextStyle(fontSize: 13, color: context.palette.ink, letterSpacing: 0.2);

  Widget _savedKeyRow() {
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.palette.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '••••••••••••••••••••',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                letterSpacing: 1.2,
                color: context.palette.inkSoft,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.lock_outline, size: 12, color: context.palette.muted),
          const SizedBox(width: 5),
          Text('已加密保存', style: settingsCaptionStyleOf(context)),
        ],
      ),
    );
  }

  Widget _inputArea() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('ai-key-input'),
          controller: _key,
          obscureText: !_reveal,
          enableSuggestions: false,
          autocorrect: false,
          style: _fieldStyle,
          onChanged: (_) {
            if (_message == null) return;
            setState(() => _message = null);
          },
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: context.palette.panel,
            hintText: '粘贴 API Key，例如 sk-…',
            hintStyle: TextStyle(fontSize: 12.5, color: context.palette.muted),
            contentPadding: const EdgeInsets.fromLTRB(12, 11, 4, 11),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 0,
              minHeight: 0,
            ),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SuffixIcon(
                  key: const ValueKey('ai-key-visibility'),
                  tooltip: _reveal ? '隐藏密钥' : '显示密钥',
                  icon: _reveal
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  onTap: () => setState(() => _reveal = !_reveal),
                ),
                _SuffixIcon(
                  key: const ValueKey('ai-key-paste'),
                  tooltip: '从剪贴板粘贴',
                  icon: Icons.content_paste,
                  onTap: _busy ? null : _paste,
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
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            AppButton(
              key: const ValueKey('ai-key-save'),
              label: _saving ? '保存中…' : '保存密钥',
              variant: AppButtonVariant.primary,
              size: AppButtonSize.compact,
              loading: _saving,
              onPressed: _busy ? null : _save,
            ),
            if (_editing) ...[
              const SizedBox(width: 8),
              AppButton(
                key: const ValueKey('ai-key-cancel'),
                label: '取消',
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.compact,
                foregroundColor: context.palette.muted,
                onPressed: _saving
                    ? null
                    : () => setState(() {
                        _editing = false;
                        _reveal = false;
                        _key.clear();
                        _message = null;
                      }),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      setState(() {
        _message = '剪贴板里没有可粘贴的文本。';
        _messageOk = false;
      });
      return;
    }
    _key.text = text;
    setState(() {
      _reveal = false;
      _message = '已从剪贴板粘贴，保存后会写入安全存储。';
      _messageOk = true;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final key = _key.text.trim();
    if (key.isEmpty) {
      setState(() {
        _message = '请先粘贴或输入 API Key。';
        _messageOk = false;
      });
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    final error = await context.read<AppState>().saveAiProviderKey(
      widget.provider.id,
      key,
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (error == null) {
        _key.clear();
        _editing = false;
        _reveal = false;
        _message = '密钥已保存，可以测试连接了。';
        _messageOk = true;
      } else {
        _message = '保存失败：$error';
        _messageOk = false;
      }
    });
  }

  Future<void> _clear() async {
    if (_busy) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '清除 API Key？',
      message: '清除后，调用「${widget.provider.name}」前需要重新填写密钥。',
      confirmLabel: '清除',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.key_off_outlined,
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final error = await context.read<AppState>().clearAiProviderKey(
        widget.provider.id,
      );
      if (!mounted) return;
      setState(() {
        _message = error == null ? '密钥已清除。' : '清除失败：$error';
        _messageOk = error == null;
        if (error == null) {
          _editing = false;
          _key.clear();
        }
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<String?> _resolveKey() async {
    final typed = _key.text.trim();
    if (typed.isNotEmpty) return typed;
    if (!_hasKey) return null;
    return context.read<AppState>().readAiProviderKey(widget.provider.id);
  }

  Future<bool> _ensureKeyForRequest() async {
    if (widget.provider.isLocal) return true;
    final key = await _resolveKey();
    if (key != null && key.isNotEmpty) return true;
    if (!mounted) return false;
    setState(() {
      _message = '还没有可用的 API Key，请先粘贴并保存。';
      _messageOk = false;
    });
    return false;
  }

  Future<void> _test() async {
    if (_testing) return;
    final probe = widget.probe ?? buildAiProviderProbe(context);
    if (!await _ensureKeyForRequest() || !mounted) return;
    final provider = widget.provider;
    final key = await _resolveKey();
    setState(() {
      _testing = true;
      _message = '正在发送一条测试消息…';
      _messageOk = true;
    });
    try {
      final result = await probe.testChat(
        baseUrl: provider.baseUrl,
        model: provider.model,
        apiKey: key,
      );
      if (!mounted) return;
      setState(() {
        _testing = false;
        _message = '连接正常 · ${result.latencyLabel} · ${provider.model}';
        _messageOk = true;
      });
    } on AiProbeException catch (error) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _message = '连接失败：${error.message}';
        _messageOk = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _message = '连接失败：$error';
        _messageOk = false;
      });
    }
  }

  Future<void> _loadModels() async {
    if (_loadingModels) return;
    final probe = widget.probe ?? buildAiProviderProbe(context);
    if (!await _ensureKeyForRequest() || !mounted) return;
    final provider = widget.provider;
    final key = await _resolveKey();
    setState(() {
      _loadingModels = true;
      _message = '正在向服务端读取模型列表…';
      _messageOk = true;
    });
    List<String> models;
    try {
      models = await probe.fetchModels(baseUrl: provider.baseUrl, apiKey: key);
    } on AiProbeException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingModels = false;
        _message = error.modelsUnsupported
            ? '这个服务不提供模型列表，请直接手动填写模型名。'
            : '读取模型失败：${error.message}';
        _messageOk = false;
      });
      return;
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingModels = false;
        _message = '读取模型失败：$error';
        _messageOk = false;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _loadingModels = false;
      _message = models.isEmpty
          ? '服务没有返回可用模型，请手动填写模型名。'
          : '读取到 ${models.length} 个模型。';
      _messageOk = models.isNotEmpty;
    });
    if (models.isEmpty) return;

    final picked = await showAiModelPicker(
      context,
      models: models,
      current: provider.model,
      providerName: provider.name,
    );
    if (picked == null || !mounted || picked == provider.model) return;
    final error = await context.read<AppState>().saveAiProvider(
      AiProviderDraft(
        id: provider.id,
        name: provider.name,
        baseUrl: provider.baseUrl,
        model: picked,
      ),
    );
    if (!mounted) return;
    setState(() {
      _message = error == null ? '已切换到模型 $picked。' : '切换模型失败：$error';
      _messageOk = error == null;
    });
  }
}

class _KeyStatePill extends StatelessWidget {
  const _KeyStatePill({required this.hasKey, required this.isLocal});

  final bool hasKey;
  final bool isLocal;

  @override
  Widget build(BuildContext context) {
    final label = hasKey
        ? '已配置'
        : isLocal
        ? '本地免密钥'
        : '未配置';
    return StatusPill(
      label,
      active: hasKey || isLocal,
      danger: !hasKey && !isLocal,
    );
  }
}

class _SuffixIcon extends StatelessWidget {
  const _SuffixIcon({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: AppIconButton(
        icon: icon,
        tooltip: tooltip,
        size: 32,
        iconSize: 15,
        color: context.palette.muted,
        onPressed: onTap,
      ),
    );
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.loading = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SoftActionButton(
      icon: icon,
      label: label,
      compact: true,
      loading: loading,
      onTap: onTap,
    );
  }
}
