import 'package:flutter/material.dart';

import '../../app/design/app_tokens.dart';

/// Icon on a tile: a rounded square, or a circle from 56px up (empty states).
/// Neutral unless it marks the accent.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, this.size = 44, this.accent = false});

  final IconData icon;
  final double size;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: accent ? colors.brandSoft : colors.muted,
        shape: size >= 56 ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: size >= 56 ? null : BorderRadius.circular(AppRadius.md),
      ),
      child: Icon(
        icon,
        color: accent ? colors.brand : colors.foreground,
        size: size * 0.5,
      ),
    );
  }
}

class Shortcut {
  const Shortcut({
    required this.id,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String id;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// A row of equal shortcuts: orange icon in a soft orange circle, label under.
class ShortcutRow extends StatelessWidget {
  const ShortcutRow(this.items, {super.key});

  final List<Shortcut> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Expanded(
            child: InkWell(
              key: Key('shortcut-${item.id}'),
              borderRadius: BorderRadius.circular(AppRadius.card),
              onTap: item.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: colors.brandSoft,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(item.icon, size: 24, color: colors.brandText),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.foreground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
