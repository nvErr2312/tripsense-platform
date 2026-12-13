import 'package:flutter/material.dart';

/// Ways out of the keyboard for the whole app. An iPhone has no back button,
/// so without them an open keyboard covers the tab bar with no way to close it.

/// A tap on anything that does not take taps itself closes the keyboard.
class DismissKeyboard extends StatelessWidget {
  const DismissKeyboard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    excludeFromSemantics: true,
    onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
    child: child,
  );
}

/// Dragging any list closes the keyboard too.
const ScrollBehavior dismissKeyboardOnDrag = _DismissOnDrag();

class _DismissOnDrag extends MaterialScrollBehavior {
  const _DismissOnDrag();

  @override
  ScrollViewKeyboardDismissBehavior getKeyboardDismissBehavior(
    BuildContext context,
  ) => ScrollViewKeyboardDismissBehavior.onDrag;
}
