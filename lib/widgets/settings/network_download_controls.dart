import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../models.dart';
import '../../services/app_http_client.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../settings_card.dart';
import '../ui_primitives.dart';
import 'settings_common.dart';

class NetworkDownloadControls extends StatefulWidget {
  const NetworkDownloadControls({
    super.key,
    required this.app,
    this.onPickCookieFile,
    this.onPickCookieFiles,
  });

  final AppState app;
  final Future<XFile?> Function()? onPickCookieFile;
  final Future<List<XFile>> Function()? onPickCookieFiles;

  @override
  State<NetworkDownloadControls> createState() =>
      NetworkDownloadControlsState();
}

class NetworkDownloadControlsState extends State<NetworkDownloadControls> {
  final TextEditingController _proxyController = TextEditingController();
  late ProxyMode _selectedProxyMode;
  late CookieMode _selectedCookieMode;
  late ProxyMode _syncedProxyMode;
  late CookieMode _syncedCookieMode;
  String? _errorText;
  String? _savedHint;
  String _syncedProxyUrl = '';
  bool _saving = false;

  bool get _busy => _saving || widget.app.downloadSettingsLoading;

  static const _cookieFileTypes = XTypeGroup(
    label: 'Cookie 文件',
    extensions: ['txt'],
  );

  @override
  void initState() {
    super.initState();
    final s = widget.app.downloadSettings;
    _selectedProxyMode = s.proxyMode;
    _selectedCookieMode = s.cookieMode;
    _syncedProxyMode = s.proxyMode;
    _syncedCookieMode = s.cookieMode;
    _syncedProxyUrl = s.proxyUrl;
    _proxyController.text = s.proxyUrl;
  }

  @override
  void didUpdateWidget(covariant NetworkDownloadControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    final s = widget.app.downloadSettings;
    if (s.proxyUrl != _syncedProxyUrl) {
      _syncedProxyUrl = s.proxyUrl;
      _proxyController.text = s.proxyUrl;
    }
    if (s.proxyMode != _syncedProxyMode) {
      _syncedProxyMode = s.proxyMode;
      _selectedProxyMode = s.proxyMode;
    }
    if (s.cookieMode != _syncedCookieMode) {
      _syncedCookieMode = s.cookieMode;
      _selectedCookieMode = s.cookieMode;
    }
  }

  @override
  void dispose() {
    _proxyController.dispose();
    super.dispose();
  }

  Future<void> _persist(
    DownloadSettings next, {
    String? okMessage,
    bool syncProxyField = false,
  }) async {
    if (_busy) return;
    setState(() {
      _saving = true;
      _errorText = null;
      _savedHint = null;
    });
    try {
      await _persistInternal(
        next,
        okMessage: okMessage,
        syncProxyField: syncProxyField,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _persistInternal(
    DownloadSettings next, {
    String? okMessage,
    bool syncProxyField = false,
  }) async {
    final error = await widget.app.saveDownloadSettings(next);
    if (!mounted) return;
    if (error != null) {
      setState(() => _errorText = error);
      return;
    }
    final latest = widget.app.downloadSettings;
    setState(() {
      _syncedProxyMode = latest.proxyMode;
      _selectedProxyMode = latest.proxyMode;
      _syncedCookieMode = latest.cookieMode;
      _selectedCookieMode = latest.cookieMode;
      if (syncProxyField || latest.proxyUrl != _syncedProxyUrl) {
        _syncedProxyUrl = latest.proxyUrl;
        _proxyController.text = latest.proxyUrl;
      }
      _savedHint = okMessage;
    });
  }

  Future<void> _selectProxyMode(ProxyMode mode) async {
    if (_busy) return;
    setState(() {
      _selectedProxyMode = mode;
      _errorText = null;
      _savedHint = null;
    });
    final current = widget.app.downloadSettings;
    if (mode == ProxyMode.custom) {
      final url = _proxyController.text.trim();
      if (url.isEmpty) return;
      await _persist(
        current.copyWith(proxyMode: mode, proxyUrl: url),
        okMessage: '代理设置已保存',
        syncProxyField: true,
      );
      return;
    }
    await _persist(current.copyWith(proxyMode: mode));
  }

  Future<void> _saveCustomProxy() async {
    if (_busy) return;
    final current = widget.app.downloadSettings;
    await _persist(
      current.copyWith(
        proxyMode: ProxyMode.custom,
        proxyUrl: _proxyController.text.trim(),
      ),
      okMessage: '自定义代理已保存',
      syncProxyField: true,
    );
  }

  Future<void> _toggleBypassCn(bool value) async {
    if (_busy) return;
    final current = widget.app.downloadSettings;
    if (_selectedProxyMode == ProxyMode.custom &&
        _proxyController.text.trim().isEmpty) {
      setState(() => _errorText = '请先填写并保存自定义代理地址。');
      return;
    }
    await _persist(
      current.copyWith(
        proxyMode: _selectedProxyMode,
        proxyUrl: _selectedProxyMode == ProxyMode.custom
            ? _proxyController.text.trim()
            : current.proxyUrl,
        bypassCnDirect: value,
      ),
    );
  }

  Future<void> _selectCookieMode(CookieMode mode) async {
    if (_busy) return;
    setState(() {
      _selectedCookieMode = mode;
      _errorText = null;
      _savedHint = null;
    });
    final current = widget.app.downloadSettings;
    if (mode == CookieMode.file && current.effectiveCookieFiles.isEmpty) {
      return;
    }
    await _persist(current.copyWith(cookieMode: mode));
  }

  Future<void> _selectBrowser(String browser) async {
    if (_busy) return;
    final current = widget.app.downloadSettings;
    await _persist(
      current.copyWith(cookieMode: CookieMode.browser, cookieBrowser: browser),
    );
  }

  Future<void> _pickCookieFiles() async {
    if (_busy) return;
    setState(() {
      _saving = true;
      _errorText = null;
      _savedHint = null;
    });
    try {
      List<XFile> picked;
      final multiPicker = widget.onPickCookieFiles;
      final singlePicker = widget.onPickCookieFile;
      if (multiPicker != null) {
        picked = await multiPicker();
      } else if (singlePicker != null) {
        final one = await singlePicker();
        picked = one == null ? const [] : [one];
      } else {
        picked = await openFiles(acceptedTypeGroups: const [_cookieFileTypes]);
      }
      if (picked.isEmpty || !mounted) return;

      final current = widget.app.downloadSettings;
      final merged = List<String>.from(current.effectiveCookieFiles);
      for (final file in picked) {
        final path = file.path.trim();
        if (path.isNotEmpty && !merged.contains(path)) {
          merged.add(path);
        }
      }
      await _persistInternal(
        current.copyWith(cookieMode: CookieMode.file, cookieFiles: merged),
        okMessage: '已保存 ${merged.length} 个 Cookie 文件（自动合并使用）',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorText = '无法打开文件选择器：$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeCookieFileAt(int index) async {
    if (_busy) return;
    final current = widget.app.downloadSettings;
    final next = List<String>.from(current.effectiveCookieFiles);
    if (index < 0 || index >= next.length) return;
    next.removeAt(index);
    await _persist(
      current.copyWith(
        cookieMode: next.isEmpty ? CookieMode.none : CookieMode.file,
        cookieFiles: next,
      ),
    );
  }

  Future<void> _clearCookieFiles() async {
    if (_busy) return;
    final current = widget.app.downloadSettings;
    await _persist(
      current.copyWith(cookieMode: CookieMode.none, cookieFiles: const []),
    );
  }

  String _browserLabel(String id) => switch (id) {
    'edge' => 'Edge',
    'chrome' => 'Chrome',
    'firefox' => 'Firefox',
    'brave' => 'Brave',
    _ => id,
  };

  bool get _customProxyDirty {
    if (_selectedProxyMode != ProxyMode.custom) return false;
    final typed = _proxyController.text.trim();
    final saved = widget.app.downloadSettings;
    return saved.proxyMode != ProxyMode.custom || typed != saved.proxyUrl.trim();
  }

  Widget _buildProxyStatusPill(DownloadSettings settings) {
    if (_selectedProxyMode == ProxyMode.custom && _customProxyDirty) {
      return const StatusPill('待保存', active: false);
    }
    return switch (settings.proxyMode) {
      ProxyMode.none => const StatusPill('直连', active: false),
      ProxyMode.system => const StatusPill('系统代理', active: true),
      ProxyMode.custom => const StatusPill('自定义代理', active: true),
    };
  }

  Widget _buildCookieStatusPill(DownloadSettings settings) {
    return switch (_selectedCookieMode) {
      CookieMode.none => const StatusPill('未启用', active: false),
      CookieMode.browser => StatusPill(
        '浏览器 · ${_browserLabel(settings.cookieBrowser)}',
        active: true,
      ),
      CookieMode.file => StatusPill(
        settings.effectiveCookieFiles.isEmpty
            ? '待添加文件'
            : '${settings.effectiveCookieFiles.length} 个文件',
        active: settings.effectiveCookieFiles.isNotEmpty,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.app.downloadSettings;
    final showBypass = _selectedProxyMode != ProxyMode.none;
    final files = settings.effectiveCookieFiles;
    final customDirty = _customProxyDirty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroupCard(
          icon: Icons.public,
          title: '网络代理',
          subtitle: '用于视频下载、播客拉取、网页抓取与在线查词',
          trailing: _buildProxyStatusPill(settings),
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SegmentedBar<ProxyMode>(
                    items: ProxyMode.values,
                    selected: _selectedProxyMode,
                    enabled: !_busy,
                    labelOf: (mode) => mode.label,
                    keyOf: (mode) => ValueKey('network-proxy-mode-${mode.id}'),
                    onSelected: _selectProxyMode,
                  ),
                  const SizedBox(height: 8),
                  Text(switch (_selectedProxyMode) {
                    ProxyMode.none => '所有视频与网页请求直连，不走代理。',
                    ProxyMode.system =>
                      '自动遵循 Windows 系统代理（推荐：已开启本机代理软件时开箱即用）。',
                    ProxyMode.custom =>
                      '手动指定本地代理地址，支持 http://、https://、socks5://。',
                  }, style: settingsCaptionStyleOf(context)),
                  if (_selectedProxyMode == ProxyMode.custom) ...[
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('network-proxy-url-field'),
                            controller: _proxyController,
                            enabled: !_busy,
                            onChanged: (_) => setState(() {
                              _errorText = null;
                              _savedHint = null;
                            }),
                            onSubmitted: (_) => _saveCustomProxy(),
                            style: TextStyle(
                              fontSize: 13,
                              color: context.palette.ink,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText:
                                  'http://127.0.0.1:7890 或 socks5://127.0.0.1:7891',
                              hintStyle: TextStyle(
                                fontSize: 12.5,
                                color: context.palette.muted,
                              ),
                              filled: true,
                              fillColor: context.palette.panelTint,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadii.md,
                                ),
                                borderSide: BorderSide(color: context.palette.border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadii.md,
                                ),
                                borderSide: BorderSide(color: context.palette.border),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadii.md,
                                ),
                                borderSide: BorderSide(
                                  color: context.palette.focusRing,
                                  width: 1.8,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppButton(
                          key: const ValueKey('network-proxy-save'),
                          label: customDirty ? '保存代理' : '已保存',
                          variant: customDirty
                              ? AppButtonVariant.primary
                              : AppButtonVariant.secondary,
                          size: AppButtonSize.regular,
                          loading: _saving,
                          onPressed: _busy ? null : _saveCustomProxy,
                        ),
                      ],
                    ),
                    if (customDirty && _proxyController.text.trim().isEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        '请填写代理地址并点击「保存代理」后生效。',
                        style: settingsCaptionStyleOf(context),
                      ),
                    ],
                    if (isSocksProxyUrl(_proxyController.text) ||
                        isSocksProxyUrl(settings.proxyUrl)) ...[
                      const SizedBox(height: 8),
                      _InlineNotice(
                        icon: Icons.info_outline,
                        text:
                            'SOCKS5 代理仅对视频/播客下载生效；阅读抓取、在线查词、AI 助手与检查更新需使用 http:// 或 https:// 代理地址。',
                        color: context.palette.inkSoft,
                        bg: context.palette.highlight,
                        border: context.palette.highlightBorder,
                      ),
                    ],
                    if (settings.hasProxyAuth) ...[
                      const SizedBox(height: 8),
                      _InlineNotice(
                        icon: Icons.lock_outline,
                        text: '已保存代理认证（账号密码已隐藏，仅修改端口或主机时才会清除）。',
                        color: context.palette.greenDeep,
                        bg: context.palette.greenSoft,
                        border: context.palette.greenBorder,
                      ),
                    ],
                  ],
                ],
              ),
            ),
            if (showBypass)
              SettingsToggleRow(
                key: const ValueKey('network-bypass-cn-switch'),
                label: '国内站点直连',
                hint: 'B 站、抖音、小红书、微博等国内网站不走代理，避免风控或超时',
                value: settings.bypassCnDirect,
                onChanged: _toggleBypassCn,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: 13,
                ),
                borderRadius: 0,
              ),
          ],
        ),
        const SizedBox(height: 14),
        SettingsGroupCard(
          icon: Icons.cookie_outlined,
          title: 'Cookie 来源',
          subtitle: '用于解决抖音抓取、YouTube 登录或机器人校验问题',
          trailing: _buildCookieStatusPill(settings),
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SegmentedBar<CookieMode>(
                    items: CookieMode.values,
                    selected: _selectedCookieMode,
                    enabled: !_busy,
                    labelOf: (mode) => mode.label,
                    keyOf: (mode) => ValueKey('network-cookie-mode-${mode.id}'),
                    onSelected: _selectCookieMode,
                  ),
                  const SizedBox(height: 10),
                  if (_selectedCookieMode == CookieMode.none)
                    Text(
                      '不附加 Cookie。抓取抖音视频或遇到 YouTube 登录/机器人校验时，请切换到浏览器或导入 cookies.txt。',
                      style: settingsCaptionStyleOf(context),
                    ),
                  if (_selectedCookieMode == CookieMode.browser) ...[
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        for (final browser in supportedCookieBrowsers)
                          _NetworkChip(
                            key: ValueKey('network-cookie-browser-$browser'),
                            label: _browserLabel(browser),
                            selected: settings.cookieBrowser == browser,
                            onTap: _busy
                                ? null
                                : () => _selectBrowser(browser),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Windows 上新版 Chrome / Edge 若因 Cookie 加密导致读取失败，可改用 Firefox，或使用插件导出 cookies.txt。',
                      style: settingsCaptionStyleOf(context),
                    ),
                  ],
                  if (_selectedCookieMode == CookieMode.file) ...[
                    if (files.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: context.palette.logBg,
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                          border: Border.all(color: context.palette.cardBorder),
                        ),
                        child: Text(
                          '尚未添加 cookies.txt（支持同时添加 YouTube、B 站等多个网站的导出文件，下载时自动合并）',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: context.palette.muted,
                          ),
                        ),
                      )
                    else
                      Column(
                        children: [
                          for (var i = 0; i < files.length; i++)
                            Padding(
                              padding: EdgeInsets.only(
                                bottom: i == files.length - 1 ? 0 : 6,
                              ),
                              child: Tooltip(
                                message: files[i],
                                child: Container(
                                  padding: const EdgeInsets.fromLTRB(
                                    10,
                                    8,
                                    6,
                                    8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: context.palette.logBg,
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.sm,
                                    ),
                                    border: Border.all(
                                      color: context.palette.cardBorder,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 28,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          color: context.palette.greenSoft,
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Icons.description_outlined,
                                          size: 14,
                                          color: context.palette.greenDeep,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              p.basename(files[i]),
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                                color: context.palette.ink,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 1),
                                            Text(
                                              files[i],
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: context.palette.muted,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      AppIconButton(
                                        key: ValueKey(
                                          'network-cookie-file-remove-$i',
                                        ),
                                        icon: Icons.close,
                                        tooltip: '移除',
                                        semanticLabel:
                                            '移除 ${p.basename(files[i])}',
                                        size: 32,
                                        iconSize: 15,
                                        danger: true,
                                        onPressed: _busy
                                            ? null
                                            : () => _removeCookieFileAt(i),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AppButton(
                          key: const ValueKey('network-cookie-file-pick'),
                          icon: Icons.add,
                          label: files.isEmpty ? '添加 cookies.txt' : '继续添加',
                          variant: AppButtonVariant.secondary,
                          size: AppButtonSize.compact,
                          onPressed: _busy ? null : _pickCookieFiles,
                        ),
                        if (files.isNotEmpty)
                          AppButton(
                            key: const ValueKey('network-cookie-file-clear'),
                            label: '全部清空',
                            variant: AppButtonVariant.ghost,
                            size: AppButtonSize.compact,
                            foregroundColor: context.palette.danger,
                            onPressed: _busy ? null : _clearCookieFiles,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '可用浏览器扩展（如 Get cookies.txt LOCALLY）分别导出多个网站的 cookies.txt 并全部添加，系统会自动合并使用。',
                      style: settingsCaptionStyleOf(context),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (_errorText != null) ...[
          const SizedBox(height: 10),
          _InlineNotice(
            icon: Icons.error_outline,
            text: _errorText!,
            color: context.palette.danger,
            bg: context.palette.dangerSoft,
            border: context.palette.dangerBorder,
          ),
        ] else if (_savedHint != null) ...[
          const SizedBox(height: 10),
          _InlineNotice(
            icon: Icons.check_circle_outline,
            text: _savedHint!,
            color: context.palette.greenDeep,
            bg: context.palette.greenSoft,
            border: context.palette.greenBorder,
          ),
        ] else if (widget.app.downloadSettingsError != null) ...[
          const SizedBox(height: 10),
          _InlineNotice(
            icon: Icons.error_outline,
            text: '读取网络配置失败：${widget.app.downloadSettingsError}',
            color: context.palette.danger,
            bg: context.palette.dangerSoft,
            border: context.palette.dangerBorder,
          ),
        ],
      ],
    );
  }
}

class _InlineNotice extends StatelessWidget {
  const _InlineNotice({
    required this.icon,
    required this.text,
    required this.color,
    required this.bg,
    required this.border,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color bg;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1.5),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, height: 1.5, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentedBar<T> extends StatelessWidget {
  const _SegmentedBar({
    required this.items,
    required this.selected,
    required this.labelOf,
    required this.keyOf,
    required this.onSelected,
    this.enabled = true,
  });

  final List<T> items;
  final T selected;
  final String Function(T) labelOf;
  final Key Function(T) keyOf;
  final ValueChanged<T> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return SlidingSegmentedControl<T>(
      value: selected,
      compact: true,
      enabled: enabled,
      onChanged: onSelected,
      options: [
        for (final item in items)
          SegmentedOption<T>(
            key: keyOf(item),
            value: item,
            label: labelOf(item),
          ),
      ],
    );
  }
}

class _NetworkChip extends StatelessWidget {
  const _NetworkChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppChoiceChip(
      label: label,
      selected: selected,
      onTap: onTap,
      compact: true,
    );
  }
}
