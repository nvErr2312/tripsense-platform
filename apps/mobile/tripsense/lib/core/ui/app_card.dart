import 'package:flutter/material.dart';

import '../../app/design/app_tokens.dart';

/// Flat card with a hairline border: the app's only card style.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = EdgeInsets.zero,
    this.color,
    this.borderColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final content = Padding(padding: padding, child: child);
    return Material(
      color: color ?? colors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: borderColor ?? colors.border),
      ),
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

/// Stand-in for a missing photo: a soft orange tile with the category icon.
class PlaceholderTile extends StatelessWidget {
  const PlaceholderTile(this.icon, {super.key, this.iconSize = 28});

  final IconData icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.colors.brandSoft,
    child: Center(
      child: Icon(icon, size: iconSize, color: context.colors.brand),
    ),
  );
}

/// Small status label.
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.color, this.background});

  final String label;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background ?? colors.muted,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: color ?? colors.foreground),
        ),
      ),
    );
  }
}
