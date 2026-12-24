import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiToaster] and [BeuiAnimatedToastStack] — a port of the
/// source `animated-toast-stack.preview.tsx`: a wrap of small secondary buttons
/// that each fire one kind of toast at the bottom of the stage.
Widget animatedToastStackDemo(BuildContext context) =>
    const _AnimatedToastStackDemo();

class _AnimatedToastStackDemo extends StatefulWidget {
  const _AnimatedToastStackDemo();

  @override
  State<_AnimatedToastStackDemo> createState() =>
      _AnimatedToastStackDemoState();
}

class _AnimatedToastStackDemoState extends State<_AnimatedToastStackDemo> {
  // Its own controller, so the toasts stay on this stage and stop with it.
  final BeuiToastController _toast = BeuiToastController();

  late final List<(String, VoidCallback)> _examples = [
    ('Plain', () => _toast.message('Link copied')),
    ('Success', () => _toast.success('Changes saved')),
    ('Error', () => _toast.error("Couldn't reach the server")),
    ('Warning', () => _toast.warning('Storage almost full')),
    (
      'Promise',
      () => _toast.promise(
        Future.delayed(const Duration(milliseconds: 1600), () => 'beui.dev'),
        loading: 'Publishing',
        success: (site) => 'Published to $site',
        error: (_) => "Couldn't publish",
      ),
    ),
    (
      'Action',
      () => _toast.show(
        title: 'Moved 4 items to trash',
        action: BeuiToastAction(
          label: 'Undo',
          onPressed: (_) => _toast.success('Restored 4 items'),
        ),
      ),
    ),
    (
      'Cancel',
      () => _toast.show(
        title: 'Delete this draft?',
        cancel: BeuiToastAction(label: 'Keep', onPressed: (_) {}),
        action: BeuiToastAction(
          label: 'Delete',
          onPressed: (_) => _toast.message('Draft deleted'),
        ),
        duration: const Duration(seconds: 8),
      ),
    ),
    (
      'Description',
      () => _toast.show(
        title: 'Invite sent',
        description: 'Maya will get an email shortly.',
        status: BeuiToastStatus.success,
        closeButton: true,
      ),
    ),
    (
      'Rich colors',
      () => _toast.show(
        title: 'Payment failed',
        status: BeuiToastStatus.error,
        richColors: true,
      ),
    ),
  ];

  @override
  void dispose() {
    _toast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The gallery gives demos an unbounded height, so the stage sets its own.
    return SizedBox(
      width: double.infinity,
      height: 380,
      child: BeuiToaster(
        controller: _toast,
        sound: true,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final (label, run) in _examples)
                  BeuiButton(
                    variant: BeuiButtonVariant.secondary,
                    size: BeuiButtonSize.sm,
                    onPressed: run,
                    child: Text(label),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
