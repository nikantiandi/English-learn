import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../theme/mobile_theme.dart';

class MobileAvatarColorPreset {
  const MobileAvatarColorPreset({
    required this.name,
    required this.background,
    required this.secondary,
    required this.foreground,
  });

  final String name;
  final Color background;
  final Color secondary;
  final Color foreground;
}

/// 与电脑端完全一致的 6 套高对比头像配色方案。
const List<MobileAvatarColorPreset> mobileAvatarPresets =
    <MobileAvatarColorPreset>[
  MobileAvatarColorPreset(
    name: '深松墨',
    background: Color(0xFF243426),
    secondary: Color(0xFF425E3B),
    foreground: Color(0xFFFFFFFF),
  ),
  MobileAvatarColorPreset(
    name: '雾靛蓝',
    background: Color(0xFF283E56),
    secondary: Color(0xFF456789),
    foreground: Color(0xFFFFFFFF),
  ),
  MobileAvatarColorPreset(
    name: '胡桃棕',
    background: Color(0xFF5C4330),
    secondary: Color(0xFF846348),
    foreground: Color(0xFFFFFFFF),
  ),
  MobileAvatarColorPreset(
    name: '远山青',
    background: Color(0xFF2C5350),
    secondary: Color(0xFF477A75),
    foreground: Color(0xFFFFFFFF),
  ),
  MobileAvatarColorPreset(
    name: '暮梅紫',
    background: Color(0xFF4E3958),
    secondary: Color(0xFF72557F),
    foreground: Color(0xFFFFFFFF),
  ),
  MobileAvatarColorPreset(
    name: '赤陶红',
    background: Color(0xFF6B3630),
    secondary: Color(0xFF965047),
    foreground: Color(0xFFFFFFFF),
  ),
];

String mobileAvatarInitial(String displayName) {
  final trimmed = displayName.trim();
  if (trimmed.isEmpty) return 'E';
  final first = String.fromCharCode(trimmed.runes.first);
  return first.toUpperCase();
}

/// 统一账号头像组件：支持本地图片头像、首字渐变色块、编辑角标与状态圆点。
class MobileAccountAvatar extends StatelessWidget {
  const MobileAccountAvatar({
    super.key,
    required this.displayName,
    this.colorIndex = 0,
    this.imagePath,
    this.size = 56,
    this.borderRadius,
    this.editable = false,
    this.onTap,
    this.statusDotColor,
  });

  final String displayName;
  final int colorIndex;
  final String? imagePath;
  final double size;
  final double? borderRadius;
  final bool editable;
  final VoidCallback? onTap;
  final Color? statusDotColor;

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    final radius = borderRadius ?? (size * 0.28);
    final preset = mobileAvatarPresets[
        colorIndex.clamp(0, mobileAvatarPresets.length - 1).toInt()];
    final initial = mobileAvatarInitial(displayName);
    final cleanedPath = imagePath?.trim();
    final hasImage = cleanedPath != null && cleanedPath.isNotEmpty;

    Widget fallbackTile() {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [preset.background, preset.secondary],
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          initial,
          style: TextStyle(
            color: preset.foreground,
            fontSize: size * 0.42,
            fontWeight: FontWeight.w700,
            height: 1.0,
          ),
        ),
      );
    }

    Widget avatarBody = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: palette.border.withValues(alpha: 0.8),
        ),
        boxShadow: size >= 52
            ? const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 1),
        child: hasImage
            ? Image.file(
                File(cleanedPath),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallbackTile(),
              )
            : fallbackTile(),
      ),
    );

    if (editable || statusDotColor != null) {
      avatarBody = SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            avatarBody,
            if (editable)
              Positioned(
                right: -3,
                bottom: -3,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: palette.panel,
                    shape: BoxShape.circle,
                    border: Border.all(color: palette.borderStrong),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x16000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.edit_outlined,
                    size: 12,
                    color: palette.inkSoft,
                  ),
                ),
              ),
            if (statusDotColor != null && !editable)
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: statusDotColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: palette.bg, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    if (onTap == null) return avatarBody;

    return Semantics(
      button: true,
      label: editable ? '编辑头像与资料' : displayName,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: avatarBody,
        ),
      ),
    );
  }
}
