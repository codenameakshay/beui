import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiSortableList], mirroring
/// `sortable-stack.preview.tsx`.
Widget sortableStackDemo(BuildContext context) => const _SortableStackDemo();

class _SortableStackDemo extends StatelessWidget {
  const _SortableStackDemo();

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    const tabular = [FontFeature.tabularFigures()];

    BeuiSortableListItem row(_Task task, int index) => BeuiSortableListItem(
      id: task.id,
      child: Row(
        children: [
          const BeuiSortableListHandle(),
          const SizedBox(width: 8),
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: task.tint.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              task.icon,
              size: 18,
              color: dark ? task.onDark : task.onLight,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: BeuiSortableListItemContent(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      fontWeight: FontWeight.w500,
                      color: colors.foreground,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    task.detail,
                    style: TextStyle(
                      fontSize: 12,
                      height: 16 / 12,
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            (index + 1).toString().padLeft(2, '0'),
            style: TextStyle(
              fontSize: 11,
              color: colors.mutedForeground,
              fontFeatures: tabular,
            ),
          ),
          const SizedBox(width: 12),
          Icon(LucideIcons.circle, size: 14, color: colors.border),
        ],
      ),
    );

    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 448),
        child: BeuiSortableList<_Task>(
          defaultItems: _tasks,
          getItemId: (task) => task.id,
          getItemLabel: (task) => task.title,
          label: 'Studio priorities',
          children: (items) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 16,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'IN THE STUDIO',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 1.98, // tracking-[0.18em]
                              color: colors.mutedForeground,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Make room for what matters.',
                            style: TextStyle(
                              fontSize: 18,
                              height: 28 / 18,
                              fontWeight: FontWeight.w500,
                              letterSpacing: -0.45, // tracking-tight
                              color: colors.foreground,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '04 tasks',
                      style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        color: colors.mutedForeground,
                        fontFeatures: tabular,
                      ),
                    ),
                  ],
                ),
              ),
              BeuiSortableListGroup(
                children: [
                  for (final (index, task) in items.indexed) row(task, index),
                ],
              ),
              const BeuiSortableListUndo(),
            ],
          ),
        ),
      ),
    );
  }
}

class _Task {
  const _Task(
    this.id,
    this.title,
    this.detail,
    this.icon, {
    required this.tint,
    required this.onLight,
    required this.onDark,
  });

  final String id;
  final String title;
  final String detail;
  final IconData icon;

  /// Tailwind's 500 (drawn at 10%), 600 and 400 of the task's color.
  final Color tint;
  final Color onLight;
  final Color onDark;
}

const _tasks = [
  _Task(
    'research',
    'Collect references',
    'Find the right direction',
    LucideIcons.file_text,
    tint: Color(0xFFFE9A00),
    onLight: Color(0xFFE17100),
    onDark: Color(0xFFFFB900),
  ),
  _Task(
    'design',
    'Explore the visual system',
    'Type, color, and composition',
    LucideIcons.palette,
    tint: Color(0xFFFF2056),
    onLight: Color(0xFFEC003F),
    onDark: Color(0xFFFF637E),
  ),
  _Task(
    'build',
    'Build the first prototype',
    'Make the interaction tangible',
    LucideIcons.layers,
    tint: Color(0xFF2B7FFF),
    onLight: Color(0xFF155DFC),
    onDark: Color(0xFF51A2FF),
  ),
  _Task(
    'ship',
    'Ship something useful',
    'Polish the details and release',
    LucideIcons.rocket,
    tint: Color(0xFF00BC7D),
    onLight: Color(0xFF009966),
    onDark: Color(0xFF00D492),
  ),
];
