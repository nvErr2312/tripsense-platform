import 'package:flutter/material.dart';

import '../../app/design/app_tokens.dart';

/// What the shell lends to tab headers: the menu button that opens the side
/// panel. Pushed copies of a tab get a back button instead; screens pumped on
/// their own get nothing.
class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.leading, required super.child});

  final Widget leading;

  static Widget? leadingOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>()?.leading;

  @override
  bool updateShouldNotify(ShellScope oldWidget) => leading != oldWidget.leading;
}

/// Header of a tab screen: menu on the left, title in the middle, the screen's
/// own actions on the right.
class TabHeader extends StatelessWidget {
  const TabHeader({
    super.key,
    required this.title,
    this.leading,
    this.subtitle,
    this.actions = const [],
    this.padding = EdgeInsets.zero,
  });

  final String title;

  /// Mark shown beside the title (the brand mark on Explore).
  final Widget? leading;
  final String? subtitle;
  final List<Widget> actions;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 56,
            child: NavigationToolbar(
              leading: ShellScope.leadingOf(context),
              middle: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[
                    leading!,
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              trailing: actions.isEmpty
                  ? null
                  : Row(mainAxisSize: MainAxisSize.min, children: actions),
              middleSpacing: AppSpacing.sm,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.colors.mutedForeground,
              ),
            ),
        ],
      ),
    );
  }
}
