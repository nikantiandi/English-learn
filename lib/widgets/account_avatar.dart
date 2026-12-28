import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class AvatarColorPreset {
  const AvatarColorPreset({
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

/// 6 套高对比、与纸感及暗色工作台协调的头像配色方案。
const List<AvatarColorPreset> accountAvatarPresets = <AvatarColorPreset>[
  AvatarColorPreset(
    name: '深松墨',
    background: Color(0xFF243426),
    secondary: Color(0xFF425E3B),
    foreground: Color(0xFFFFFFFF),
  ),
  AvatarColorPreset(
    name: '雾靛蓝',
    background: Color(0xFF283E56),
    secondary: Color(0xFF456789),
    foreground: Color(0xFFFFFFFF),
  ),
  AvatarColorPreset(
    name: '胡桃棕',
    background: Color(0xFF5C4330),
    secondary: Color(0xFF846348),
    foreground: Color(0xFFFFFFFF),
  ),
  AvatarColorPreset(
    name: '远山青',
    background: Color(0xFF2C5350),
    secondary: Color(0xFF477A75),
    foreground: Color(0xFFFFFFFF),
  ),
  AvatarColorPreset(
    name: '暮梅紫',
    background: Color(0xFF4E3958),
    secondary: Color(0xFF72557F),
    foreground: Color(0xFFFFFFFF),
  ),
  AvatarColorPreset(
    name: '赤陶红',
    background: Color(0xFF6B3630),
    secondary: Color(0xFF965047),
    foreground: Color(0xFFFFFFFF),
  ),
];

String accountAvatarInitial(String displayName) {
  final trimmed = displayName.trim();
  if (trimmed.isEmpty) return 'E';
  final first = String.fromCharCode(trimmed.runes.first);
  return first.toUpperCase();
}

/// 统一账号头像组件：支持本地图片头像、首字色块头像、hover 编辑态和状态圆点。
class AccountAvatar extends StatefulWidget {
  const AccountAvatar({
    super.key,
    required this.displayName,
    this.colorIndex = 0,
    this.imagePath,
    this.size = 44,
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
  State<AccountAvatar> createState() => _AccountAvatarState();
}

class _AccountAvatarState extends State<AccountAvatar> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final radius = widget.borderRadius ?? (widget.size * 0.28);
    final preset =
        accountAvatarPresets[widget.colorIndex
            .clamp(0, accountAvatarPresets.length - 1)
            .toInt()];
    final initial = accountAvatarInitial(widget.displayName);
    final imagePath = widget.imagePath?.trim();
    final hasImage = imagePath != null && imagePath.isNotEmpty;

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
            fontSize: widget.size * 0.42,
            fontWeight: FontWeight.w600,
            height: 1.0,
          ),
        ),
      );
    }

    Widget avatarBody = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: _focused
              ? context.palette.focusRing
              : (_hovered && widget.editable
                    ? context.palette.green
                    : context.palette.border.withValues(alpha: 0.75)),
          width: _focused ? 2.0 : 1.0,
        ),
        boxShadow: widget.size >= 52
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
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasImage)
              Image.file(
                File(imagePath),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallbackTile(),
              )
            else
              fallbackTile(),
            if (widget.editable)
              AnimatedOpacity(
                opacity: _hovered ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 140),
                child: Container(
                  color: const Color(0x78000000),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.photo_camera_outlined,
                    size: widget.size * 0.32,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (widget.editable || widget.statusDotColor != null) {
      avatarBody = SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            avatarBody,
            if (widget.editable)
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: context.palette.panel,
                    shape: BoxShape.circle,
                    border: Border.all(color: context.palette.borderStrong),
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
                    color: context.palette.inkSoft,
                  ),
                ),
              ),
            if (widget.statusDotColor != null && !widget.editable)
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: widget.statusDotColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: context.palette.bg, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    if (widget.onTap == null) return avatarBody;

    return Semantics(
      button: true,
      label: widget.editable ? '编辑头像与资料' : widget.displayName,
      child: Tooltip(
        message: widget.editable ? '点击编辑头像与资料' : '',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: FocusableActionDetector(
            onFocusChange: (focused) => setState(() => _focused = focused),
            child: GestureDetector(
              onTap: widget.onTap,
              child: avatarBody,
            ),
          ),
        ),
      ),
    );
  }
}
