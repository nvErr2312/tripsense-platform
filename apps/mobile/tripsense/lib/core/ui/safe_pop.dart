import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import 'app_icons.dart';

extension SafePop on BuildContext {
  /// Goes back, or to [fallback] when this screen is the only one (opened from
  /// a link), where a plain `pop` would throw.
  void popOr(String fallback, [Object? result]) =>
      canPop() ? pop(result) : go(fallback);
}

/// AppBar `leading` for screens a link can open on their own. With something
/// to go back to it returns null, so the AppBar shows its usual back arrow;
/// alone on the stack it returns an arrow that goes to Explore.
Widget? linkBack(BuildContext context) {
  if (Navigator.of(context).canPop()) return null;
  return IconButton(
    key: const Key('link-back'),
    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
    icon: const Icon(AppIcons.arrowLeft),
    onPressed: () => context.go(Routes.explore),
  );
}
