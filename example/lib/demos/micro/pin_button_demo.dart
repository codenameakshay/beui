import 'package:beui/beui.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiPinButton]. Three notes, each pinned on its own.
Widget pinButtonDemo(BuildContext context) => const Center(
  widthFactor: 1,
  heightFactor: 1,
  child: SizedBox(
    width: 256,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _NoteRow(title: 'Q3 roadmap'),
        SizedBox(height: 6),
        _NoteRow(title: 'Launch checklist'),
        SizedBox(height: 6),
        _NoteRow(title: 'Ideas backlog'),
      ],
    ),
  ),
);

class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 12, right: 6, top: 6, bottom: 6),
      decoration: BoxDecoration(
        border: Border.all(color: BeuiColors.resolve(context).border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14),
            ),
          ),
          BeuiPinButton(sound: true, showLabel: false, name: title),
        ],
      ),
    );
  }
}
