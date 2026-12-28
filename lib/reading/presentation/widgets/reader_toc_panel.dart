import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../theme.dart';
import '../../application/reading_controller.dart';
import '../../domain/models.dart';
import '../reader_colors.dart';

class ReaderTocEntry {
  const ReaderTocEntry({
    required this.paragraphIndex,
    required this.title,
    required this.level,
  });

  final int paragraphIndex;
  final String title;
  final int level;
}

ReaderColors _resolveTocColors(BuildContext context, ReaderColors? explicit) {
  if (explicit != null) return explicit;
  final palette = context.palette;
  try {
    final pageTheme = context.select(
      (ReadingController controller) => controller.settings.pageTheme,
    );
    return ReaderColors.fromTheme(pageTheme, palette);
  } catch (_) {
    return ReaderColors.fromTheme(ReadingPageTheme.paper, palette);
  }
}

class ReaderTocPanel extends StatelessWidget {
  const ReaderTocPanel({
    super.key,
    required this.entries,
    required this.onSelected,
    this.colors,
  });

  final List<ReaderTocEntry> entries;
  final ValueChanged<int> onSelected;
  final ReaderColors? colors;

  @override
  Widget build(BuildContext context) {
    final resolvedColors = _resolveTocColors(context, colors);
    final size = MediaQuery.sizeOf(context);
    final dialogWidth = math.min(420.0, math.max(240.0, size.width - 80.0));
    final dialogHeight = math.min(420.0, math.max(200.0, size.height - 160.0));
    return Theme(
      data: readingDialogTheme(resolvedColors),
      child: AlertDialog(
        title: const Text('文章目录'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420, maxHeight: 420),
          child: SizedBox(
            width: dialogWidth,
            height: dialogHeight,
            child: ListView.builder(
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];
                return ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                  ),
                  contentPadding: EdgeInsets.only(
                    left: 12.0 * (entry.level - 1) + 8.0,
                    right: 8.0,
                  ),
                  title: Text(
                    entry.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: entry.level == 1
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: resolvedColors.text,
                    ),
                  ),
                  onTap: () => onSelected(entry.paragraphIndex),
                );
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

Future<void> showReaderTocPanel(
  BuildContext context,
  List<ReaderTocEntry> entries,
  ValueChanged<int> onSelected, {
  ReaderColors? colors,
}) {
  ReaderColors resolvedColors;
  if (colors != null) {
    resolvedColors = colors;
  } else {
    final palette = context.palette;
    try {
      resolvedColors = ReaderColors.fromTheme(
        context.read<ReadingController>().settings.pageTheme,
        palette,
      );
    } catch (_) {
      resolvedColors = ReaderColors.fromTheme(ReadingPageTheme.paper, palette);
    }
  }
  final isDark =
      ThemeData.estimateBrightnessForColor(resolvedColors.background) ==
      Brightness.dark;
  return showDialog<void>(
    context: context,
    barrierColor: isDark ? Colors.black54 : Colors.black26,
    builder: (_) => ReaderTocPanel(
      entries: entries,
      onSelected: onSelected,
      colors: resolvedColors,
    ),
  );
}
