import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../ui_primitives.dart';

TextStyle settingsCaptionStyleOf(BuildContext context) => TextStyle(
  fontSize: 12.5,
  height: 1.6,
  color: context.palette.muted,
);

TextStyle get settingsCaptionStyle => TextStyle(
  fontSize: 12.5,
  height: 1.6,
  color: AppColors.muted,
);

class SettingsFieldLabel extends StatelessWidget {
  const SettingsFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: context.palette.inkSoft,
      ),
    );
  }
}

class SettingsToggleRow extends StatefulWidget {
  const SettingsToggleRow({
    super.key,
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    this.borderRadius = 10,
  });

  final String label;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  State<SettingsToggleRow> createState() => _SettingsToggleRowState();
}

class _SettingsToggleRowState extends State<SettingsToggleRow> {
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: widget.value,
      label: widget.label,
      hint: widget.hint,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          splashFactory: NoSplash.splashFactory,
          hoverColor: context.palette.hover.withValues(alpha: 0.48),
          highlightColor: context.palette.hover.withValues(alpha: 0.72),
          onHighlightChanged: (h) {
            if (_pressed != h) setState(() => _pressed = h);
          },
          onFocusChange: (f) {
            if (_focused != f) setState(() => _focused = f);
          },
          onTap: () => widget.onChanged(!widget.value),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: _focused
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(widget.borderRadius),
                    border: Border.all(color: context.palette.focusRing, width: 2.0),
                  )
                : const BoxDecoration(),
            child: Padding(
              padding: widget.padding,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.label,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: context.palette.ink,
                          ),
                        ),
                        const SizedBox(height: 2.5),
                        Text(widget.hint, style: settingsCaptionStyleOf(context)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  ExcludeSemantics(
                    child: AppToggleSwitch(
                      value: widget.value,
                      pressed: _pressed,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
