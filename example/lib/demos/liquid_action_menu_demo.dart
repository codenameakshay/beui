import 'package:beui/beui.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiLiquidActionMenu], mirroring
/// `liquid-action-menu.preview.tsx`: four actions on a round trigger, with the
/// last pick shown above the menu.
Widget liquidActionMenuDemo(BuildContext context) => Center(
  child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 720),
    child: const _LiquidActionMenuStage(),
  ),
);

class _LiquidActionMenuStage extends StatefulWidget {
  const _LiquidActionMenuStage();

  @override
  State<_LiquidActionMenuStage> createState() => _LiquidActionMenuStageState();
}

class _LiquidActionMenuStageState extends State<_LiquidActionMenuStage> {
  String _status = 'Pick an action';

  void _set(String message) => setState(() => _status = message);

  @override
  Widget build(BuildContext context) {
    final muted = BeuiColors.resolve(context).mutedForeground;
    return SizedBox(
      height: 420,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned(
            top: 24,
            left: 16,
            right: 16,
            child: Semantics(
              liveRegion: true,
              child: Text(
                _status,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: muted),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 64,
            child: Center(
              child: BeuiLiquidActionMenu(
                items: [
                  BeuiLiquidActionItem(
                    id: 'upload',
                    label: 'Upload file',
                    icon: const Icon(LucideIcons.upload),
                    onSelect: () => _set('Upload started'),
                  ),
                  BeuiLiquidActionItem(
                    id: 'note',
                    label: 'New note',
                    icon: const Icon(LucideIcons.square_pen),
                    onSelect: () => _set('Note created'),
                  ),
                  BeuiLiquidActionItem(
                    id: 'share',
                    label: 'Share link',
                    icon: const Icon(LucideIcons.link_2),
                    onSelect: () => _set('Link copied'),
                  ),
                  BeuiLiquidActionItem(
                    id: 'scan',
                    label: 'Scan',
                    icon: const Icon(LucideIcons.scan_line),
                    onSelect: () => _set('Scanner opened'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
