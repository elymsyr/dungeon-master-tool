import 'package:flutter/widgets.dart';

/// Disposes a dialog's controllers when the dialog leaves the tree.
///
/// `showDialog(...).whenComplete(controller.dispose)` is too early: the future
/// completes on pop, while the closing animation still builds the field, and
/// the screen turns red ("used after being disposed").
class DisposeOnUnmount extends StatefulWidget {
  final List<ChangeNotifier> owned;
  final Widget child;

  const DisposeOnUnmount({super.key, required this.owned, required this.child});

  @override
  State<DisposeOnUnmount> createState() => _DisposeOnUnmountState();
}

class _DisposeOnUnmountState extends State<DisposeOnUnmount> {
  @override
  void dispose() {
    for (final notifier in widget.owned) {
      notifier.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
