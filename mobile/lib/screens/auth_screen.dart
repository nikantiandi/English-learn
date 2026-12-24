import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/mobile_cloud_client.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.autoCheckHealth = true});

  final bool autoCheckHealth;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegister = false;
  bool _showServerSettings = false;
  bool _busy = false;
  bool _obscurePassword = true;
  bool _inviteRequired = false;
  bool _allowRegister = true;
  bool _testingConnection = false;
  bool? _healthOk;
  String? _healthStatus;
  String? _error;

  late final TextEditingController _serverCtrl;
  final _usernameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _inviteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final initialUrl = context.read<MobileAppState>().serverUrl;
    _serverCtrl = TextEditingController(
      text: initialUrl.isEmpty ? defaultCloudServerUrl : initialUrl,
    );
    if (widget.autoCheckHealth) {
      _checkServerHealth();
    }
  }

  @override
  void dispose() {
    _serverCtrl.dispose();
    _usernameCtrl.dispose();
    _displayNameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _inviteCtrl.dispose();
    super.dispose();
  }

  Future<void> _checkServerHealth({bool userInitiated = false}) async {
    if (userInitiated) {
      setState(() {
        _testingConnection = true;
        _healthStatus = null;
        _healthOk = null;
      });
    }
    try {
      final health = await context
          .read<MobileAppState>()
          .cloudClient
          .checkHealth(_serverCtrl.text);
      if (!mounted) return;
      final regHint = !health.allowRegister
          ? '仅管理员开户'
          : (health.inviteCodeRequired ? '开放注册·需邀请码' : '开放注册');
      setState(() {
        _allowRegister = health.allowRegister;
        _inviteRequired = health.inviteCodeRequired;
        if (!_allowRegister) _isRegister = false;
        if (userInitiated) {
          _healthOk = true;
          _healthStatus = '连接正常 · 服务版本 ${health.version}（$regHint）';
        }
      });
    } catch (e) {
      if (!mounted) return;
      if (userInitiated) {
        setState(() {
          _healthOk = false;
          _healthStatus = '连接失败：$e';
        });
      }
    } finally {
      if (mounted && userInitiated) {
        setState(() => _testingConnection = false);
      }
    }
  }

  bool _isCleartextRemoteUrl(String raw) {
    final norm = normalizeServerUrl(raw).toLowerCase();
    if (!norm.startsWith('http://')) return false;
    final uri = Uri.tryParse(norm);
    final host = uri?.host ?? '';
    return host != 'localhost' && host != '127.0.0.1';
  }

  Future<void> _submit() async {
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;
    final serverUrl = normalizeServerUrl(_serverCtrl.text);

    if (username.length < 3) {
      setState(() => _error = '用户名至少 3 位（支持字母、数字、下划线或连字符）。');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = '密码长度至少 6 位。');
      return;
    }
    if (_isRegister && password != _confirmCtrl.text) {
      setState(() => _error = '两次输入的密码不一致。');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final state = context.read<MobileAppState>();
      if (_isRegister) {
        await state.register(
          serverUrl: serverUrl,
          username: username,
          password: password,
          displayName: _displayNameCtrl.text.trim(),
          inviteCode: _inviteCtrl.text.trim(),
        );
      } else {
        await state.login(
          serverUrl: serverUrl,
          username: username,
          password: password,
        );
      }
      TextInput.finishAutofillContext();
    } catch (e) {
      if (mounted) {
        setState(() => _error = '$e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = MobileAppPalette.of(context);
    final authNotice =
        context.select<MobileAppState, String?>((s) => s.authNotice);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (authNotice != null && authNotice.isNotEmpty) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: palette.highlight,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: palette.highlightBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 18,
                            color: palette.starActive,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              authNotice,
                              style: TextStyle(
                                fontSize: 13,
                                color: palette.ink,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                context.read<MobileAppState>().clearAuthNotice(),
                            icon: Icon(
                              Icons.close,
                              size: 16,
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.asset(
                        'assets/brand/app_mark.png',
                        width: 72,
                        height: 72,
                        errorBuilder: (_, _, _) => CircleAvatar(
                          radius: 36,
                          backgroundColor: palette.accent,
                          child: Text(
                            'EL',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: palette.onAccent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'English Learn',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: palette.ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '随身精听与深度精读 · 与电脑端实时双向同步',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: palette.muted,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<bool>(
                            segments: [
                              const ButtonSegment(
                                value: false,
                                label: Text('登录'),
                              ),
                              if (_allowRegister)
                                const ButtonSegment(
                                  value: true,
                                  label: Text('注册新账号'),
                                ),
                            ],
                            selected: {_isRegister},
                            onSelectionChanged: (sel) {
                              setState(() {
                                _isRegister = sel.first;
                                _error = null;
                              });
                            },
                          ),
                          const SizedBox(height: 18),
                          AutofillGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TextField(
                                  controller: _usernameCtrl,
                                  textInputAction: TextInputAction.next,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  autofillHints: _isRegister
                                      ? const [AutofillHints.newUsername]
                                      : const [AutofillHints.username],
                                  decoration: const InputDecoration(
                                    labelText: '用户名',
                                    hintText: '3-32 位字母、数字或下划线',
                                    prefixIcon: Icon(Icons.person_outline),
                                  ),
                                ),
                                if (_isRegister) ...[
                                  const SizedBox(height: 12),
                                  TextField(
                                    controller: _displayNameCtrl,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.name],
                                    decoration: const InputDecoration(
                                      labelText: '昵称（可选）',
                                      prefixIcon: Icon(Icons.badge_outlined),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _passwordCtrl,
                                  obscureText: _obscurePassword,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  autofillHints: _isRegister
                                      ? const [AutofillHints.newPassword]
                                      : const [AutofillHints.password],
                                  textInputAction: _isRegister
                                      ? TextInputAction.next
                                      : TextInputAction.done,
                                  onSubmitted: (_) {
                                    if (!_isRegister && !_busy) _submit();
                                  },
                                  decoration: InputDecoration(
                                    labelText: '密码',
                                    hintText: '至少 6 位',
                                    prefixIcon: const Icon(Icons.lock_outline),
                                    suffixIcon: IconButton(
                                      tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                                      onPressed: () => setState(
                                        () => _obscurePassword = !_obscurePassword,
                                      ),
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                    ),
                                  ),
                                ),
                                if (_isRegister) ...[
                                  const SizedBox(height: 12),
                                  TextField(
                                    controller: _confirmCtrl,
                                    obscureText: _obscurePassword,
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    autofillHints: const [
                                      AutofillHints.newPassword,
                                    ],
                                    textInputAction: _inviteRequired
                                        ? TextInputAction.next
                                        : TextInputAction.done,
                                    decoration: const InputDecoration(
                                      labelText: '确认密码',
                                      prefixIcon: Icon(Icons.lock_reset_outlined),
                                    ),
                                  ),
                                  if (_inviteRequired) ...[
                                    const SizedBox(height: 12),
                                    TextField(
                                      controller: _inviteCtrl,
                                      decoration: const InputDecoration(
                                        labelText: '邀请码',
                                        prefixIcon: Icon(Icons.vpn_key_outlined),
                                      ),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: palette.dangerSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: palette.dangerBorder),
                              ),
                              child: Text(
                                _error!,
                                style: TextStyle(
                                  color: palette.danger,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: _busy ? null : _submit,
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            child: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(_isRegister ? '注册并开始学习' : '登录'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(
                      () => _showServerSettings = !_showServerSettings,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.dns_outlined,
                            size: 16,
                            color: palette.muted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '服务器地址设置',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: palette.muted,
                            ),
                          ),
                          Icon(
                            _showServerSettings
                                ? Icons.expand_less
                                : Icons.expand_more,
                            size: 18,
                            color: palette.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_showServerSettings) ...[
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('auth_server_url_field'),
                            controller: _serverCtrl,
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            onChanged: (_) => setState(() {
                              _healthStatus = null;
                              _healthOk = null;
                            }),
                            onSubmitted: (_) =>
                                _checkServerHealth(userInitiated: true),
                            decoration: const InputDecoration(
                              labelText: '云端服务器地址',
                              hintText: defaultCloudServerUrl,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: _testingConnection
                                ? null
                                : () => _checkServerHealth(userInitiated: true),
                            child: _testingConnection
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('测试连接'),
                          ),
                        ),
                      ],
                    ),
                    if (_healthStatus != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _healthOk == true
                              ? palette.greenSoft
                              : palette.dangerSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _healthOk == true
                                ? palette.greenBorder
                                : palette.dangerBorder,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _healthOk == true
                                  ? Icons.check_circle_outline
                                  : Icons.error_outline,
                              size: 16,
                              color: _healthOk == true
                                  ? palette.greenDeep
                                  : palette.danger,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _healthStatus!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: _healthOk == true
                                      ? palette.greenDeep
                                      : palette.danger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_isCleartextRemoteUrl(_serverCtrl.text)) ...[
                      const SizedBox(height: 6),
                      Text(
                        '提示：当前为 HTTP 明文地址，服务端配置 HTTPS 证书后建议切换为 https://。',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.muted,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
