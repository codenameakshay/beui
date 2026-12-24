import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiDropdownMenu], mirroring the source
/// `dropdown-menu.preview.tsx`: an `Options` pill over a labelled panel with
/// shortcuts, a submenu, checkbox rows, a radio group, a disabled radio and a
/// destructive row.
Widget dropdownMenuDemo(BuildContext context) => const _DropdownMenuDemo();

class _DropdownMenuDemo extends StatefulWidget {
  const _DropdownMenuDemo();

  @override
  State<_DropdownMenuDemo> createState() => _DropdownMenuDemoState();
}

class _DropdownMenuDemoState extends State<_DropdownMenuDemo> {
  bool _statusBar = true;
  bool _compact = false;
  String _panel = 'bottom';

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Padding(
      padding: const EdgeInsets.only(top: 64),
      child: BeuiDropdownMenu(
        sound: true,
        // Source preview: `w-56` (224).
        width: 224,
        trigger: Container(
          height: 40,
          padding: const EdgeInsets.only(left: 20, right: 16),
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Options',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: colors.foreground,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                LucideIcons.chevron_down,
                size: 16,
                color: colors.mutedForeground,
              ),
            ],
          ),
        ),
        items: [
          const BeuiDropdownLabel('My account'),
          const BeuiDropdownItem(
            label: 'Profile',
            icon: LucideIcons.user,
            shortcut: '⇧⌘P',
          ),
          const BeuiDropdownItem(
            label: 'Billing',
            icon: LucideIcons.credit_card,
            shortcut: '⌘B',
          ),
          const BeuiDropdownItem(
            label: 'Settings',
            icon: LucideIcons.settings,
            shortcut: '⌘,',
          ),
          const BeuiDropdownSubMenu(
            label: 'Share',
            icon: LucideIcons.share_2,
            items: [
              BeuiDropdownItem(label: 'Email', icon: LucideIcons.mail),
              BeuiDropdownItem(
                label: 'Message',
                icon: LucideIcons.message_square,
              ),
              BeuiDropdownItem(label: 'Copy link', icon: LucideIcons.link_2),
            ],
          ),
          const BeuiDropdownSeparator(),
          const BeuiDropdownLabel('View'),
          BeuiDropdownCheckboxItem(
            label: 'Status bar',
            checked: _statusBar,
            onCheckedChange: (value) => setState(() => _statusBar = value),
          ),
          BeuiDropdownCheckboxItem(
            label: 'Compact rows',
            checked: _compact,
            onCheckedChange: (value) => setState(() => _compact = value),
          ),
          const BeuiDropdownSeparator(),
          const BeuiDropdownLabel('Panel'),
          BeuiDropdownRadioGroup(
            value: _panel,
            onValueChange: (value) => setState(() => _panel = value),
            items: const [
              BeuiDropdownRadioItem(value: 'bottom', label: 'Bottom'),
              BeuiDropdownRadioItem(value: 'right', label: 'Right'),
              BeuiDropdownRadioItem(
                value: 'hidden',
                label: 'Hidden',
                enabled: false,
              ),
            ],
          ),
          const BeuiDropdownSeparator(),
          const BeuiDropdownItem(
            label: 'Log out',
            icon: LucideIcons.log_out,
            shortcut: '⇧⌘Q',
            destructive: true,
          ),
        ],
      ),
    );
  }
}
