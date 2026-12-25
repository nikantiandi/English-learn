import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../services/account_sync_controller.dart';
import '../services/cloud_sync_store.dart';
import '../services/user_profile_store.dart';
import '../theme.dart';
import 'account_avatar.dart';
import 'ui_primitives.dart';

/// 打开「编辑个人资料」弹窗（修改昵称、学习目标/签名、预设头像颜色或上传本地图片）。
Future<bool?> showEditProfileDialog(
  BuildContext context,
  AccountSyncController controller,
) {
  return showDialog<bool>(
    context: context,
    barrierColor: AppColors.dialogBarrier,
    builder: (_) => _EditProfileDialog(controller: controller),
  );
}

/// 打开「云端账号登录 / 注册」弹窗。
Future<bool?> showCloudAuthDialog(
  BuildContext context,
  AccountSyncController controller, {
  bool initialRegisterMode = false,
}) {
  return showDialog<bool>(
    context: context,
    barrierColor: AppColors.dialogBarrier,
    builder: (_) => _CloudAuthDialog(
      controller: controller,
      initialRegisterMode: initialRegisterMode,
    ),
  );
}

class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({required this.controller});

  final AccountSyncController controller;

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  static const List<String> _goalPresets = <String>[
    '备战考研英语 · 每日真题与精读',
    '每日精听 15 分钟 · 坚持打卡',
    '外刊阅读与积累本复盘',
  ];

  late final TextEditingController _nicknameController;
  late final TextEditingController _bioController;
  late int _selectedColorIndex;
  String? _pendingAvatarPath;
  bool _clearAvatarImage = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = widget.controller.profile;
    _nicknameController = TextEditingController(
      text: widget.controller.displayName,
    );
    _bioController = TextEditingController(text: profile.effectiveBio);
    _selectedColorIndex = profile.safeColorIndex;
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  String? get _effectivePreviewImagePath {
    if (_clearAvatarImage) return null;
    return _pendingAvatarPath ?? widget.controller.profile.avatarImagePath;
  }

  Future<void> _pickAvatarImage() async {
    if (_saving) return;
    final picked = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: '图片文件',
          extensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
        ),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() {
      _pendingAvatarPath = picked.path;
      _clearAvatarImage = false;
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final nickname = _nicknameController.text.trim();
    if (nickname.isEmpty) {
      setState(() => _error = '请输入昵称。');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.updateProfile(
        nickname: nickname,
        bio: _bioController.text.trim().isEmpty
            ? UserProfile.defaultBio
            : _bioController.text.trim(),
        avatarColorIndex: _selectedColorIndex,
        avatarSourceFilePath: _pendingAvatarPath,
        clearAvatarImage: _clearAvatarImage,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '保存资料失败：$error';
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final previewName = _nicknameController.text.trim().isEmpty
        ? UserProfile.defaultNickname
        : _nicknameController.text.trim();
    final previewImage = _effectivePreviewImagePath;

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '编辑个人资料',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '设置头像、昵称与学习目标，会显示在账号页与左下角侧栏。',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppIconButton(
                      icon: Icons.close,
                      tooltip: '关闭',
                      semanticLabel: '关闭编辑资料弹窗',
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.panelTint,
                    borderRadius: BorderRadius.circular(AppRadii.lg),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Row(
                    children: [
                      AccountAvatar(
                        displayName: previewName,
                        colorIndex: _selectedColorIndex,
                        imagePath: previewImage,
                        size: 58,
                        borderRadius: 16,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                AppButton(
                                  key: const ValueKey(
                                    'edit-profile-pick-avatar',
                                  ),
                                  icon: Icons.photo_library_outlined,
                                  label: previewImage == null
                                      ? '选择本地图片'
                                      : '更换图片',
                                  size: AppButtonSize.compact,
                                  onPressed: _saving ? null : _pickAvatarImage,
                                ),
                                if (previewImage != null)
                                  AppButton(
                                    key: const ValueKey(
                                      'edit-profile-clear-avatar',
                                    ),
                                    icon: Icons.restart_alt,
                                    label: '使用字母头像',
                                    size: AppButtonSize.compact,
                                    variant: AppButtonVariant.ghost,
                                    onPressed: _saving
                                        ? null
                                        : () => setState(() {
                                            _pendingAvatarPath = null;
                                            _clearAvatarImage = true;
                                          }),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (
                                  var i = 0;
                                  i < accountAvatarPresets.length;
                                  i++
                                )
                                  _AvatarColorSwatch(
                                    preset: accountAvatarPresets[i],
                                    selected:
                                        previewImage == null &&
                                        _selectedColorIndex == i,
                                    onTap: _saving
                                        ? null
                                        : () => setState(() {
                                            _selectedColorIndex = i;
                                            _pendingAvatarPath = null;
                                            _clearAvatarImage = true;
                                          }),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('edit-profile-nickname-field'),
                  controller: _nicknameController,
                  enabled: !_saving,
                  maxLength: 24,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _save(),
                  decoration: const InputDecoration(
                    labelText: '昵称',
                    hintText: '输入你希望显示的名称',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('edit-profile-bio-field'),
                  controller: _bioController,
                  enabled: !_saving,
                  maxLength: 60,
                  onSubmitted: (_) => _save(),
                  decoration: const InputDecoration(
                    labelText: '学习目标 / 个人签名',
                    hintText: '写一句提醒自己的学习目标',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in _goalPresets)
                      AppChoiceChip(
                        label: preset,
                        selected: _bioController.text.trim() == preset,
                        onTap: _saving
                            ? null
                            : () => setState(() {
                                _bioController.text = preset;
                              }),
                      ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  _InlineErrorBanner(message: _error!),
                ],
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AppButton(
                      label: '取消',
                      variant: AppButtonVariant.ghost,
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                    ),
                    const SizedBox(width: 8),
                    AppButton(
                      key: const ValueKey('edit-profile-save-button'),
                      icon: Icons.check,
                      label: _saving ? '保存中…' : '保存资料',
                      variant: AppButtonVariant.primary,
                      loading: _saving,
                      onPressed: _saving ? null : _save,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AvatarColorSwatch extends StatelessWidget {
  const _AvatarColorSwatch({
    required this.preset,
    required this.selected,
    this.onTap,
  });

  final AvatarColorPreset preset;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '头像配色 ${preset.name}',
      child: Tooltip(
        message: preset.name,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [preset.background, preset.secondary],
              ),
              border: Border.all(
                color: selected ? AppColors.focusRing : AppColors.border,
                width: selected ? 2.2 : 1.0,
              ),
            ),
            alignment: Alignment.center,
            child: selected
                ? const Icon(Icons.check, size: 14, color: Colors.white)
                : null,
          ),
        ),
      ),
    );
  }
}

class _CloudAuthDialog extends StatefulWidget {
  const _CloudAuthDialog({
    required this.controller,
    required this.initialRegisterMode,
  });

  final AccountSyncController controller;
  final bool initialRegisterMode;

  @override
  State<_CloudAuthDialog> createState() => _CloudAuthDialogState();
}

class _CloudAuthDialogState extends State<_CloudAuthDialog> {
  late final TextEditingController _serverUrlController;
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _displayNameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _inviteController = TextEditingController();

  late bool _registerMode;
  bool _obscurePassword = true;
  bool _showServerSettings = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _registerMode = widget.initialRegisterMode;
    _serverUrlController = TextEditingController(
      text: widget.controller.effectiveServerUrl,
    );
  }

  @override
  void dispose() {
    _serverUrlController.dispose();
    _usernameController.dispose();
    _displayNameController.dispose();
    _passwordController.dispose();
    _inviteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    final rawUrl = _serverUrlController.text.trim();

    if (username.length < 3) {
      setState(() => _error = '用户名至少 3 位（字母、数字、下划线或连字符）。');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = '密码长度至少 6 位。');
      return;
    }
    try {
      normalizeCloudServerUrl(rawUrl);
    } on FormatException catch (e) {
      setState(() {
        _error = e.message;
        _showServerSettings = true;
      });
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.authenticate(
        registerMode: _registerMode,
        serverUrl: rawUrl,
        username: username,
        password: password,
        displayName: _displayNameController.text.trim(),
        inviteCode: _inviteController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.greenSoft,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: AppColors.greenBorder),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.cloud_sync_outlined,
                        size: 20,
                        color: AppColors.greenDeep,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _registerMode ? '注册云端账号' : '登录云端账号',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '登录后电脑端与安卓 App 自动双向同步阅读文章、积累本生词与精听进度。',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppIconButton(
                      icon: Icons.close,
                      tooltip: '关闭',
                      semanticLabel: '关闭登录弹窗',
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SlidingSegmentedControl<bool>(
                  value: _registerMode,
                  expand: true,
                  enabled: !_submitting,
                  options: const [
                    SegmentedOption<bool>(
                      key: ValueKey('auth-mode-login'),
                      value: false,
                      label: '账号登录',
                    ),
                    SegmentedOption<bool>(
                      key: ValueKey('auth-mode-register'),
                      value: true,
                      label: '注册新账号',
                    ),
                  ],
                  onChanged: (next) => setState(() {
                    _registerMode = next;
                    _error = null;
                  }),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const ValueKey('auth-dialog-username'),
                  controller: _usernameController,
                  enabled: !_submitting,
                  autofocus: true,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '用户名',
                    hintText: '3-32 位字母、数字、下划线或连字符',
                    prefixIcon: Icon(Icons.alternate_email, size: 17),
                  ),
                ),
                if (_registerMode) ...[
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('auth-dialog-displayname'),
                    controller: _displayNameController,
                    enabled: !_submitting,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: '显示昵称（可选）',
                      hintText: '留空默认使用用户名',
                      prefixIcon: Icon(Icons.badge_outlined, size: 17),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('auth-dialog-password'),
                  controller: _passwordController,
                  enabled: !_submitting,
                  obscureText: _obscurePassword,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: '密码',
                    hintText: '至少 6 位',
                    prefixIcon: const Icon(Icons.lock_outline, size: 17),
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 17,
                      ),
                      onPressed: () => setState(
                        () => _obscurePassword = !_obscurePassword,
                      ),
                    ),
                  ),
                ),
                if (_registerMode) ...[
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('auth-dialog-invite'),
                    controller: _inviteController,
                    enabled: !_submitting,
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: '邀请码（如服务器要求）',
                      hintText: '默认留空即可',
                      prefixIcon: Icon(Icons.vpn_key_outlined, size: 17),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    key: const ValueKey('auth-dialog-toggle-server'),
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                    onTap: () => setState(
                      () => _showServerSettings = !_showServerSettings,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _showServerSettings
                                ? Icons.expand_less
                                : Icons.tune_outlined,
                            size: 14,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _showServerSettings
                                ? '收起服务器地址'
                                : '自定义同步服务器地址',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_showServerSettings) ...[
                  const SizedBox(height: 8),
                  TextField(
                    key: const ValueKey('auth-dialog-server-url'),
                    controller: _serverUrlController,
                    enabled: !_submitting,
                    decoration: const InputDecoration(
                      labelText: '同步服务器地址',
                      hintText: '例如 http://47.93.63.138:8765',
                      prefixIcon: Icon(Icons.dns_outlined, size: 17),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  _InlineErrorBanner(message: _error!),
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AppButton(
                      label: '稍后再说',
                      variant: AppButtonVariant.ghost,
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).pop(false),
                    ),
                    const SizedBox(width: 8),
                    AppButton(
                      key: const ValueKey('auth-dialog-submit'),
                      icon: _registerMode
                          ? Icons.person_add_outlined
                          : Icons.login_outlined,
                      label: _submitting
                          ? '正在提交…'
                          : (_registerMode ? '注册并登录' : '登录并开启同步'),
                      variant: AppButtonVariant.primary,
                      loading: _submitting,
                      onPressed: _submitting ? null : _submit,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineErrorBanner extends StatelessWidget {
  const _InlineErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.dangerBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 15, color: AppColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: AppColors.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
