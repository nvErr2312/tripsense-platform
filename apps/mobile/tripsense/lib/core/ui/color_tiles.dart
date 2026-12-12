import 'package:flutter/material.dart';

import '../../app/design/app_tokens.dart';

/// Icon on a tile: a rounded square, or a circle from 56px up (empty states).
/// Neutral unless it marks the accent.
class IconBadge extends StatelessWidget {
  const IconBadge(
    this.icon, {
    super.key,
    this.size = 44,
    this.accent = false,
    this.tone,
  });

  final IconData icon;
  final double size;
  final bool accent;

  /// Colours the badge to tell kinds apart in a list.
  final AppTone? tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color:
            tone?.soft(context) ?? (accent ? colors.brandSoft : colors.muted),
        shape: size >= 56 ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: size >= 56 ? null : BorderRadius.circular(AppRadius.md),
      ),
      child: Icon(
        icon,
        color:
            tone?.strong(context) ??
            (accent ? colors.brand : colors.foreground),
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
    this.tone = AppTone.orange,
  });

  final String id;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final AppTone tone;
}

/// A row of equal shortcuts: icon in a soft circle of its tone, label under.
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
                        color: item.tone.soft(context),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        item.icon,
                        size: 24,
                        color: item.tone.strong(context),
                      ),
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
