import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/mobile_profile_store.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import 'account_avatar.dart';

Future<bool?> showMobileEditProfileSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _EditProfileSheet(),
  );
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet();

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final TextEditingController _nicknameCtrl;
  late final TextEditingController _bioCtrl;
  late int _colorIndex;
  String? _avatarPath;
  bool _clearAvatar = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final state = context.read<MobileAppState>();
    _nicknameCtrl = TextEditingController(text: state.profile.nickname);
    _bioCtrl = TextEditingController(text: state.profile.bio);
    _colorIndex = state.profile.safeColorIndex;
    _avatarPath = state.profile.avatarImagePath;
  }

  @override
  void dispose() {
    _nicknameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final picked = await context.read<MobileAppState>().pickLocalImageFile();
      if (picked == null || !mounted) return;
      setState(() {
        _avatarPath = picked;
        _clearAvatar = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '选择图片失败：$e');
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<MobileAppState>().updateProfile(
            nickname: _nicknameCtrl.text.trim(),
            bio: _bioCtrl.text.trim(),
            avatarColorIndex: _colorIndex,
            newAvatarSourcePath: _clearAvatar ? null : _avatarPath,
            clearAvatarImage: _clearAvatar,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '保存资料失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    final state = context.read<MobileAppState>();
    final fallbackName = (state.user?.displayName.trim().isNotEmpty == true)
        ? state.user!.displayName.trim()
        : (state.user?.username ?? MobileUserProfile.defaultNickname);
    final previewName = _nicknameCtrl.text.trim().isNotEmpty
        ? _nicknameCtrl.text.trim()
        : fallbackName;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '编辑个人资料',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '自定义昵称、头像与学习目标，保存在本机。',
              style: TextStyle(fontSize: 12.5, color: palette.muted),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                MobileAccountAvatar(
                  displayName: previewName,
                  colorIndex: _colorIndex,
                  imagePath: _clearAvatar ? null : _avatarPath,
                  size: 64,
                  borderRadius: 18,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _pickImage,
                        icon: const Icon(Icons.photo_library_outlined, size: 17),
                        label: const Text('选择头像'),
                      ),
                      if (!_clearAvatar &&
                          _avatarPath != null &&
                          _avatarPath!.isNotEmpty)
                        TextButton(
                          onPressed: _saving
                              ? null
                              : () => setState(() => _clearAvatar = true),
                          child: const Text('恢复首字'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              '默认头像配色',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: palette.inkSoft,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (var i = 0; i < mobileAvatarPresets.length; i++)
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() => _colorIndex = i),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            mobileAvatarPresets[i].background,
                            mobileAvatarPresets[i].secondary,
                          ],
                        ),
                        border: Border.all(
                          color: _colorIndex == i
                              ? palette.green
                              : palette.cardBorder,
                          width: _colorIndex == i ? 2.5 : 1.0,
                        ),
                      ),
                      child: _colorIndex == i
                          ? const Icon(
                              Icons.check,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('edit_profile_nickname_field'),
              controller: _nicknameCtrl,
              enabled: !_saving,
              maxLength: 24,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: '显示昵称',
                hintText: '留空则显示云端昵称（$fallbackName）',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('edit_profile_bio_field'),
              controller: _bioCtrl,
              enabled: !_saving,
              maxLines: 2,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: '学习目标 / 个性签名',
                hintText: MobileUserProfile.defaultBio,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(
                _error!,
                style: TextStyle(fontSize: 12.5, color: palette.danger),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => Navigator.pop(context, false),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('edit_profile_save_button'),
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('保存资料'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
