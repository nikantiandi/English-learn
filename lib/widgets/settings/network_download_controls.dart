import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../models.dart';
import '../../services/app_http_client.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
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
    setState(() {
      _errorText = null;
      _savedHint = null;
    });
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
    final current = widget.app.downloadSettings;
    await _persist(
      current.copyWith(cookieMode: CookieMode.browser, cookieBrowser: browser),
    );
  }

  Future<void> _pickCookieFiles() async {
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
      await _persist(
        current.copyWith(cookieMode: CookieMode.file, cookieFiles: merged),
        okMessage: '已保存 ${merged.length} 个 Cookie 文件（自动合并使用）',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorText = '无法打开文件选择器：$error');
    }
  }

  Future<void> _removeCookieFileAt(int index) async {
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

  @override
  Widget build(BuildContext context) {
    final settings = widget.app.downloadSettings;
    final showBypass = _selectedProxyMode != ProxyMode.none;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SettingsFieldLabel('网络代理'),
        const SizedBox(height: 8),
        _SegmentedBar<ProxyMode>(
          items: ProxyMode.values,
          selected: _selectedProxyMode,
          labelOf: (mode) => mode.label,
          keyOf: (mode) => ValueKey('network-proxy-mode-${mode.id}'),
          onSelected: _selectProxyMode,
        ),
        const SizedBox(height: 8),
        Text(switch (_selectedProxyMode) {
          ProxyMode.none => '所有视频链接直连，不走代理。',
          ProxyMode.system => '自动遵循 Windows 系统代理（推荐：已开启本机代理软件时开箱即用）。',
          ProxyMode.custom => '手动指定本地代理地址，支持 http://、https://、socks5://。',
        }, style: settingsCaptionStyle),
        if (_selectedProxyMode == ProxyMode.custom) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: TextField(
                    key: const ValueKey('network-proxy-url-field'),
                    controller: _proxyController,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _saveCustomProxy(),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.ink,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText:
                          'http://127.0.0.1:7890 或 socks5://127.0.0.1:7891',
                      hintStyle: TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                      filled: true,
                      fillColor: AppColors.panel,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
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
                        borderSide: BorderSide(
                          color: AppColors.greenDeep,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const ValueKey('network-proxy-save'),
                onPressed: _saveCustomProxy,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: AppColors.onAccent,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(fontSize: 12),
                ),
                child: const Text('保存'),
              ),
            ],
          ),
          if (isSocksProxyUrl(_proxyController.text) ||
              isSocksProxyUrl(settings.proxyUrl)) ...[
            const SizedBox(height: 6),
            Text(
              '提示：SOCKS5 代理仅对视频/播客下载生效；阅读抓取、在线查词、AI 助手与检查更新需使用 http:// 或 https:// 代理地址。',
              style: TextStyle(
                fontSize: 11,
                height: 1.5,
                color: AppColors.accent,
              ),
            ),
          ],
          if (settings.hasProxyAuth) ...[
            const SizedBox(height: 6),
            Text(
              '已保存代理认证（账号密码已隐藏，仅修改端口或主机时才会清除）。',
              style: TextStyle(
                fontSize: 11,
                height: 1.5,
                color: AppColors.greenDeep,
              ),
            ),
          ],
        ],
        if (showBypass) ...[
          const SizedBox(height: 10),
          SettingsToggleRow(
            key: const ValueKey('network-bypass-cn-switch'),
            label: '国内站点直连',
            hint: 'B 站、抖音、小红书、微博等国内网站不走代理，避免风控或超时',
            value: settings.bypassCnDirect,
            onChanged: _toggleBypassCn,
          ),
        ],
        const SizedBox(height: 16),
        Divider(height: 1, color: AppColors.cardBorder),
        const SizedBox(height: 16),
        const SettingsFieldLabel('Cookie 来源'),
        const SizedBox(height: 8),
        _SegmentedBar<CookieMode>(
          items: CookieMode.values,
          selected: _selectedCookieMode,
          labelOf: (mode) => mode.label,
          keyOf: (mode) => ValueKey('network-cookie-mode-${mode.id}'),
          onSelected: _selectCookieMode,
        ),
        const SizedBox(height: 8),
        if (_selectedCookieMode == CookieMode.none)
          Text(
            '不附加 Cookie。抓取抖音视频或遇到 YouTube 登录/机器人校验时，请启用下方任一方式。',
            style: settingsCaptionStyle,
          ),
        if (_selectedCookieMode == CookieMode.browser) ...[
          const SizedBox(height: 2),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final browser in supportedCookieBrowsers)
                _NetworkChip(
                  key: ValueKey('network-cookie-browser-$browser'),
                  label: _browserLabel(browser),
                  selected: settings.cookieBrowser == browser,
                  onTap: () => _selectBrowser(browser),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Windows 上新版 Chrome / Edge 若因 Cookie 加密导致读取失败，可改用 Firefox，或使用插件导出 cookies.txt。',
            style: settingsCaptionStyle,
          ),
        ],
        if (_selectedCookieMode == CookieMode.file) ...[
          const SizedBox(height: 2),
          Builder(
            builder: (context) {
              final files = settings.effectiveCookieFiles;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (files.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.logBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        '尚未添加 cookies.txt（支持同时添加 YouTube、B 站等多个网站的导出文件，下载时自动合并）',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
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
                                padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                                decoration: BoxDecoration(
                                  color: AppColors.logBg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AppColors.cardBorder,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.description_outlined,
                                      size: 14,
                                      color: AppColors.greenDeep,
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        '${p.basename(files[i])}  ·  ${files[i]}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.inkSoft,
                                        ),
                                      ),
                                    ),
                                    InkWell(
                                      key: ValueKey(
                                        'network-cookie-file-remove-$i',
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                      onTap: () => _removeCookieFileAt(i),
                                      child: Padding(
                                        padding: EdgeInsets.all(4),
                                        child: Icon(
                                          Icons.close,
                                          size: 13,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('network-cookie-file-pick'),
                        onPressed: _pickCookieFiles,
                        icon: const Icon(Icons.add, size: 14),
                        label: Text(files.isEmpty ? '添加 cookies.txt' : '继续添加'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.inkSoft,
                          side: BorderSide(color: AppColors.border),
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          textStyle: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      if (files.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        TextButton(
                          key: const ValueKey('network-cookie-file-clear'),
                          onPressed: _clearCookieFiles,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.muted,
                            minimumSize: const Size(0, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            textStyle: const TextStyle(fontSize: 11.5),
                          ),
                          child: const Text('全部清空'),
                        ),
                      ],
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          Text(
            '可用浏览器扩展（如 Get cookies.txt LOCALLY）分别导出多个网站的 cookies.txt 并全部添加，系统会自动合并使用。',
            style: settingsCaptionStyle,
          ),
        ],
        if (_errorText != null) ...[
          const SizedBox(height: 8),
          Text(
            _errorText!,
            style: TextStyle(fontSize: 11.5, color: AppColors.danger),
          ),
        ] else if (_savedHint != null) ...[
          const SizedBox(height: 8),
          Text(
            _savedHint!,
            style: TextStyle(fontSize: 11.5, color: AppColors.greenDeep),
          ),
        ] else if (widget.app.downloadSettingsError != null) ...[
          const SizedBox(height: 8),
          Text(
            '读取网络配置失败：${widget.app.downloadSettingsError}',
            style: TextStyle(fontSize: 11.5, color: AppColors.danger),
          ),
        ],
      ],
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
  });

  final List<T> items;
  final T selected;
  final String Function(T) labelOf;
  final Key Function(T) keyOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.logBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items)
            InkWell(
              key: keyOf(item),
              borderRadius: BorderRadius.circular(7),
              onTap: () => onSelected(item),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: item == selected
                      ? AppColors.accent
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  labelOf(item),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: item == selected
                        ? FontWeight.w500
                        : FontWeight.w400,
                    color: item == selected ? AppColors.onAccent : AppColors.inkSoft,
                  ),
                ),
              ),
            ),
        ],
      ),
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
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.greenSoft : AppColors.panel,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppColors.greenBorder : AppColors.cardBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? AppColors.greenDeep : AppColors.inkSoft,
          ),
        ),
      ),
    );
  }
}
