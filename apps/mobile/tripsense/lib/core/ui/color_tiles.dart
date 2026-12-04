import 'package:flutter/material.dart';

import '../../app/design/app_tokens.dart';

/// Accent colours for things that sit side by side (services, shortcuts).
abstract final class AppTileColors {
  static const orange = Color(0xFFD9480F);
  static const rose = Color(0xFFD9304F);
  static const teal = Color(0xFF0E7C9B);
  static const green = Color(0xFF0E8F6E);
  static const brown = Color(0xFF9C5B21);
}

/// Rounded square holding one icon in its own colour.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, this.color, {super.key, this.size = 44});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(size * 0.34),
    ),
    child: Icon(icon, color: color, size: size * 0.52),
  );
}

class Shortcut {
  const Shortcut({
    required this.id,
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final String id;
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
}

/// A row of equal shortcut tiles.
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
              borderRadius: BorderRadius.circular(AppRadius.xl),
              onTap: item.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Column(
                  children: [
                    IconBadge(item.icon, item.color, size: 54),
                    const SizedBox(height: 6),
                    Text(
                      item.label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.foreground,
                        fontWeight: FontWeight.w700,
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
