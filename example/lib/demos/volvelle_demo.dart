import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiVolvelle], mirroring `volvelle.preview.tsx`.
Widget volvelleDemo(BuildContext context) => const _VolvelleDemo();

BeuiVolvelleAction _a(String name, String value, String note) =>
    BeuiVolvelleAction(name: name, value: value, note: note);

final _items = <BeuiVolvelleItem>[
  BeuiVolvelleItem(
    id: 'mail',
    name: 'Mail',
    key: 'M',
    icon: BeuiVolvelleIcons.mail,
    value: '3',
    note: 'unread messages',
    actions: [
      _a('Compose', 'New', 'blank mail'),
      _a('Unread', '3', 'waiting for you'),
      _a('Drafts', '1', 'left unsent'),
    ],
  ),
  BeuiVolvelleItem(
    id: 'calendar',
    name: 'Calendar',
    key: 'C',
    icon: BeuiVolvelleIcons.calendar,
    value: '12m',
    note: 'until standup',
    actions: [
      _a('Today', '4', 'events today'),
      _a('Week', '17', 'events this week'),
      _a('Book', '30m', 'next free slot'),
    ],
  ),
  BeuiVolvelleItem(
    id: 'tasks',
    name: 'Tasks',
    key: 'T',
    icon: BeuiVolvelleIcons.tasks,
    value: '2',
    note: 'due today',
    actions: [
      _a('Add', 'New', 'task for today'),
      _a('Today', '2', 'still to do'),
      _a('Later', '9', 'can wait'),
    ],
  ),
  BeuiVolvelleItem(
    id: 'notes',
    name: 'Notes',
    key: 'N',
    icon: BeuiVolvelleIcons.notes,
    value: '5',
    note: 'pinned notes',
    actions: [
      _a('Write', 'New', 'empty page'),
      _a('Recent', '8', 'edited this week'),
      _a('Pinned', '5', 'kept on top'),
    ],
  ),
  BeuiVolvelleItem(
    id: 'files',
    name: 'Files',
    key: 'F',
    icon: BeuiVolvelleIcons.files,
    value: '6',
    note: 'shared with you',
    actions: [
      _a('Upload', 'Add', 'from this device'),
      _a('Recent', '11', 'opened this week'),
      _a('Shared', '6', 'from your team'),
    ],
  ),
  BeuiVolvelleItem(
    id: 'people',
    name: 'People',
    key: 'P',
    icon: BeuiVolvelleIcons.people,
    value: '4',
    note: 'online now',
    actions: [
      _a('Call', '4', 'can pick up'),
      _a('Message', '2', 'open chats'),
      _a('Invite', 'Link', 'to share'),
    ],
  ),
  BeuiVolvelleItem(
    id: 'focus',
    name: 'Focus',
    key: 'O',
    icon: BeuiVolvelleIcons.focus,
    value: '25m',
    note: 'ready to start',
    actions: [
      _a('Short', '25m', 'then a break'),
      _a('Long', '50m', 'then a walk'),
      _a('Silent', '90m', 'nobody gets in'),
    ],
  ),
  BeuiVolvelleItem(
    id: 'search',
    name: 'Search',
    key: 'S',
    icon: BeuiVolvelleIcons.search,
    value: 'Find',
    note: 'anything, anywhere',
    actions: [
      _a('Files', '214', 'to look through'),
      _a('People', '38', 'in your team'),
      _a('Web', 'Out', 'to the internet'),
    ],
  ),
];

class _VolvelleDemo extends StatefulWidget {
  const _VolvelleDemo();

  @override
  State<_VolvelleDemo> createState() => _VolvelleDemoState();
}

class _VolvelleDemoState extends State<_VolvelleDemo> {
  String _selection = '';

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final base = DefaultTextStyle.of(context).style;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BeuiVolvelle(
                items: _items,
                onChoose: (item, action) => setState(
                  () => _selection = action != null
                      ? '${item.name} / ${action.name}'
                      : item.name,
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  _selection.isEmpty
                      ? 'Drag from the button to a tool. Keep going to see its actions.'
                      : _selection,
                  textAlign: TextAlign.center,
                  style: base.merge(
                    TextStyle(fontSize: 14, color: colors.mutedForeground),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
