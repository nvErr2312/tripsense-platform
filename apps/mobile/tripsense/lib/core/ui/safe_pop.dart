import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

extension SafePop on BuildContext {
  /// Goes back, or to [fallback] when this screen is the only one (opened from
  /// a link), where a plain `pop` would throw.
  void popOr(String fallback, [Object? result]) =>
      canPop() ? pop(result) : go(fallback);
}
