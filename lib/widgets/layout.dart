import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Two groups of content: beside each other where there is room, such as on a
/// tablet or a phone held sideways, and under each other on a phone.
///
/// Turning the device keeps what is typed and what is running, because both
/// ways are the same widgets in the same place.
class SideBySide extends StatelessWidget {
  const SideBySide({required this.left, required this.right, super.key});

  final List<Widget> left;
  final List<Widget> right;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Large text needs wider columns.
      final text = MediaQuery.textScalerOf(context).scale(16) / 16;
      final wide = right.isNotEmpty && box.maxWidth >= Sizes.columns * text.clamp(1, 2);
      Widget column(List<Widget> children) => Flexible(
        flex: wide ? 1 : 0,
        fit: wide ? FlexFit.tight : FlexFit.loose,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
      return Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
        spacing: wide ? 24 : 0,
        children: [column(left), column(right)],
      );
    },
  );
}

/// A list with what was picked from it beside it, where there is room. On a
/// phone it is only the list, and [onShow] opens what is tapped.
class ListAndDetail<T extends Object> extends StatefulWidget {
  const ListAndDetail({
    required this.items,
    required this.idOf,
    required this.list,
    required this.detail,
    required this.onShow,
    super.key,
  });

  /// What can be picked, in the order of the list.
  final List<T> items;
  final Object Function(T item) idOf;

  /// The list, with the item shown beside it, if any.
  final Widget Function(T? shown, ValueChanged<T> onTap) list;
  final Widget Function(T item) detail;
  final ValueChanged<T> onShow;

  @override
  State<ListAndDetail<T>> createState() => _ListAndDetailState<T>();
}

class _ListAndDetailState<T extends Object> extends State<ListAndDetail<T>> {
  /// What the person tapped. Until then the first one shows.
  Object? _picked;

  T? _find(Object? id) => widget.items.where((i) => widget.idOf(i) == id).firstOrNull;

  /// The device was turned and only the list fits now: what the person was
  /// reading opens on top of it.
  void _narrow() {
    final item = _find(_picked);
    _picked = null;
    final inFront = TickerMode.valuesOf(context).enabled && (ModalRoute.of(context)?.isCurrent ?? true);
    if (item == null || !inFront) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onShow(item);
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final split = box.maxWidth >= Sizes.split;
      if (!split && _picked != null) _narrow();
      final shown = split ? _find(_picked) ?? widget.items.firstOrNull : null;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: shown == null ? box.maxWidth : (box.maxWidth * 0.4).clamp(320, 420),
            child: widget.list(shown, split ? (item) => setState(() => _picked = widget.idOf(item)) : widget.onShow),
          ),
          if (shown != null) ...[
            const VerticalDivider(width: 1),
            Expanded(
              child: KeyedSubtree(key: ValueKey(widget.idOf(shown)), child: widget.detail(shown)),
            ),
          ],
        ],
      );
    },
  );
}
