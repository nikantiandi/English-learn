import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/ai_provider_probe.dart';
import '../services/app_http_client.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'settings/settings_common.dart';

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
    barrierColor: AppColors.dialogBarrier,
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
      backgroundColor: AppColors.panel,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.border),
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
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.providerName == null
                              ? '${widget.models.length} 个可用模型'
                              : '${widget.providerName} · ${widget.models.length} 个可用模型',
                          style: settingsCaptionStyle,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close, size: 17, color: AppColors.muted),
                    constraints: const BoxConstraints.tightFor(
                      width: 30,
                      height: 30,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              child: TextField(
                key: const ValueKey('ai-model-picker-search'),
                controller: _search,
                autofocus: true,
                onChanged: (value) => setState(() => _query = value),
                style: TextStyle(fontSize: 12.5, color: AppColors.ink),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: AppColors.panelTint,
                  hintText: '搜索模型名',
                  hintStyle: TextStyle(fontSize: 12, color: AppColors.muted),
                  prefixIcon: Icon(
                    Icons.search,
                    size: 15,
                    color: AppColors.muted,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 0,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: AppColors.green),
                  ),
                ),
              ),
            ),
            Divider(height: 1, color: AppColors.cardBorder),
            Flexible(
              child: visible.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text('没有匹配的模型', style: settingsCaptionStyle),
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
                          hoverColor: AppColors.hover,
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
                                      fontSize: 12.5,
                                      color: selected
                                          ? AppColors.greenDeep
                                          : AppColors.ink,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                                if (selected)
                                  Icon(
                                    Icons.check,
                                    size: 15,
                                    color: AppColors.greenDeep,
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
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.key_outlined, size: 14, color: AppColors.inkSoft),
              const SizedBox(width: 7),
              const SettingsFieldLabel('API Key'),
              const SizedBox(width: 8),
              _KeyStatePill(hasKey: _hasKey, isLocal: provider.isLocal),
              const Spacer(),
              if (_hasKey && !_editing)
                TextButton(
                  key: const ValueKey('ai-key-replace'),
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _editing = true;
                          _reveal = false;
                          _message = null;
                        }),
                  style: _linkStyle(AppColors.greenDeep),
                  child: const Text('更换'),
                ),
              if (_hasKey && !_editing)
                TextButton(
                  key: const ValueKey('ai-key-clear'),
                  onPressed: _busy ? null : _clear,
                  style: _linkStyle(AppColors.danger),
                  child: const Text('清除'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (showInput) _inputArea() else _savedKeyRow(),
          if (showInput) ...[
            const SizedBox(height: 5),
            Text(
              '只写入 Windows 安全存储，不进入 config.json；保存后不会回显。',
              style: settingsCaptionStyle,
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              _SmallAction(
                key: const ValueKey('ai-probe-button'),
                icon: Icons.wifi_tethering,
                label: _testing ? '测试中…' : '测试连接',
                onTap: _busy ? null : _test,
              ),
              const SizedBox(width: 8),
              _SmallAction(
                key: const ValueKey('ai-models-button'),
                icon: Icons.format_list_bulleted,
                label: _loadingModels ? '读取中…' : '获取模型',
                onTap: _busy ? null : _loadModels,
              ),
            ],
          ),
          if (_message != null) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_testing || _loadingModels)
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: AppColors.greenDeep,
                    ),
                  )
                else
                  Icon(
                    _messageOk
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                    size: 13,
                    color: _messageOk ? AppColors.greenDeep : AppColors.danger,
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _message!,
                    style: TextStyle(
                      fontSize: 10.8,
                      height: 1.5,
                      color: _messageOk ? AppColors.muted : AppColors.danger,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  bool get _busy => _saving || _testing || _loadingModels;

  ButtonStyle _linkStyle(Color color) => TextButton.styleFrom(
    foregroundColor: color,
    minimumSize: Size.zero,
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    textStyle: const TextStyle(fontSize: 11),
  );

  TextStyle get _fieldStyle =>
      TextStyle(fontSize: 12.5, color: AppColors.ink, letterSpacing: 0.2);

  Widget _savedKeyRow() {
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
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
                color: AppColors.inkSoft,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.lock_outline, size: 12, color: AppColors.muted),
          const SizedBox(width: 5),
          Text('已加密保存', style: settingsCaptionStyle),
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
            fillColor: AppColors.panel,
            hintText: '粘贴 API Key，例如 sk-…',
            hintStyle: TextStyle(fontSize: 12, color: AppColors.muted),
            contentPadding: const EdgeInsets.fromLTRB(11, 11, 4, 11),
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
                  onTap: _paste,
                ),
              ],
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: AppColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: AppColors.green),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            FilledButton(
              key: const ValueKey('ai-key-save'),
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.onAccent,
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(fontSize: 11.5),
              ),
              child: Text(_saving ? '保存中…' : '保存密钥'),
            ),
            if (_editing) ...[
              const SizedBox(width: 8),
              TextButton(
                key: const ValueKey('ai-key-cancel'),
                onPressed: _saving
                    ? null
                    : () => setState(() {
                        _editing = false;
                        _reveal = false;
                        _key.clear();
                        _message = null;
                      }),
                style: _linkStyle(AppColors.muted),
                child: const Text('取消'),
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          '清除 API Key？',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
        content: Text(
          '清除后，调用「${widget.provider.name}」前需要重新填写密钥。',
          style: TextStyle(
            fontSize: 12.5,
            height: 1.7,
            color: AppColors.inkSoft,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: _linkStyle(AppColors.inkSoft),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: AppColors.onDanger,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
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
    final color = hasKey || isLocal ? AppColors.greenDeep : AppColors.danger;
    final background = hasKey || isLocal
        ? AppColors.greenSoft
        : AppColors.dangerSoft;
    final border = hasKey || isLocal
        ? AppColors.greenBorder
        : AppColors.dangerBorder;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 9.5, height: 1.2, color: color),
      ),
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
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 15),
      color: AppColors.muted,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 30, height: 30),
      padding: EdgeInsets.zero,
    );
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 13),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.inkSoft,
        side: BorderSide(color: AppColors.border),
        backgroundColor: AppColors.panel,
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        textStyle: const TextStyle(fontSize: 11),
      ),
    );
  }
}
