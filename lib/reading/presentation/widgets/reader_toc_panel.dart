import 'package:material_ui/material_ui.dart';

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

class ReaderTocPanel extends StatelessWidget {
  const ReaderTocPanel({
    super.key,
    required this.entries,
    required this.onSelected,
  });

  final List<ReaderTocEntry> entries;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('文章目录'),
      content: SizedBox(
        width: 420,
        height: 420,
        child: ListView.builder(
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            return ListTile(
              contentPadding: EdgeInsets.only(left: 12.0 * (entry.level - 1)),
              title: Text(entry.title),
              onTap: () => onSelected(entry.paragraphIndex),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

Future<void> showReaderTocPanel(
  BuildContext context,
  List<ReaderTocEntry> entries,
  ValueChanged<int> onSelected,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => ReaderTocPanel(entries: entries, onSelected: onSelected),
  );
}
