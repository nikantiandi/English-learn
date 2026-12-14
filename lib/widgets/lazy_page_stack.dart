import 'package:material_ui/material_ui.dart';

/// Stable slots mount on first visit. A transient slot (e.g. a player) is
/// instead disposed as soon as the user leaves it.
class LazyPageStack extends StatefulWidget {
  const LazyPageStack({
    super.key,
    required this.index,
    required this.children,
    this.transientIndex,
  }) : assert(index >= 0 && index < children.length);

  final int index;
  final List<Widget> children;
  final int? transientIndex;

  @override
  State<LazyPageStack> createState() => _LazyPageStackState();
}

class _LazyPageStackState extends State<LazyPageStack> {
  final _visited = <int>{};

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.index);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          if (i == widget.index ||
              (i != widget.transientIndex && _visited.contains(i)))
            Visibility(
              key: ValueKey(i),
              visible: i == widget.index,
              maintainState: true,
              child: widget.children[i],
            ),
      ],
    );
  }
}
