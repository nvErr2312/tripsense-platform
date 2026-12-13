import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/app_tokens.dart';

/// The screen's floating main action: a black pill that lifts off the page.
class AppFab extends StatelessWidget {
  const AppFab({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.heroTag,
  });

  final VoidCallback? onPressed;
  final Widget label;
  final Widget? icon;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        boxShadow: AppShadows.float,
      ),
      child: Material(
        color: colors.primary,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed == null
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  onPressed!();
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: IconTheme.merge(
              data: IconThemeData(color: colors.primaryForeground, size: 20),
              child: DefaultTextStyle.merge(
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: colors.primaryForeground,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[icon!, const SizedBox(width: 8)],
                    label,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round icon button. [filled] is the main action (black), otherwise a soft
/// grey disc. [floating] adds a white disc with a shadow, for use over maps.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.filled = true,
    this.floating = false,
    this.active = false,
    this.size = 44,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool filled;
  final bool floating;
  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = onPressed != null;
    final Color background;
    final Color foreground;
    if (floating) {
      background = active ? colors.primary : Colors.white;
      foreground = active ? colors.primaryForeground : const Color(0xFF0A0A0A);
    } else if (filled) {
      background = enabled ? colors.primary : colors.muted;
      foreground = enabled ? colors.primaryForeground : colors.mutedForeground;
    } else {
      background = colors.muted;
      foreground = enabled ? colors.foreground : colors.mutedForeground;
    }
    final button = Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: Material(
        color: background,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? onPressed : null,
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: IconTheme.merge(
                data: IconThemeData(color: foreground, size: size * 0.48),
                child: icon,
              ),
            ),
          ),
        ),
      ),
    );
    final shaped = floating
        ? DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: AppShadows.float,
            ),
            child: button,
          )
        : button;
    return tooltip == null ? shaped : Tooltip(message: tooltip, child: shaped);
  }
}

/// Small grey pill with an icon and a short label, for an inline secondary
/// action such as adding a stop to one day. The tap area stays 44 high.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: colors.muted,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: colors.foreground),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
