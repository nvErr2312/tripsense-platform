import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/app_tokens.dart';
import 'app_icons.dart';

/// One tappable row: optional leading, title, subtitle and trailing.
class AppListTile extends StatelessWidget {
  const AppListTile({
    super.key,
    this.leading,
    this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.contentPadding,
  });

  final Widget? leading;
  final Widget? title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final muted = enabled ? null : colors.mutedForeground;
    return InkWell(
      onTap: enabled ? onTap : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding:
              contentPadding ??
              const EdgeInsets.symmetric(
                horizontal: AppSpacing.page,
                vertical: AppSpacing.sm,
              ),
          child: Row(
            children: [
              if (leading != null) ...[
                IconTheme.merge(
                  data: IconThemeData(size: 22, color: muted),
                  child: leading!,
                ),
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (title != null)
                      DefaultTextStyle.merge(
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: muted,
                        ),
                        child: title!,
                      ),
                    if (subtitle != null)
                      DefaultTextStyle.merge(
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.mutedForeground,
                        ),
                        child: subtitle!,
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.sm),
                IconTheme.merge(
                  data: IconThemeData(size: 22, color: colors.mutedForeground),
                  child: trailing!,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounded square check box.
class AppCheckbox extends StatelessWidget {
  const AppCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool?>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      checked: value,
      label: semanticLabel,
      enabled: onChanged != null,
      child: InkResponse(
        radius: 22,
        onTap: onChanged == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onChanged!(!value);
              },
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: value ? colors.primary : colors.card,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                  color: value ? colors.primary : colors.ring,
                  width: 1.5,
                ),
              ),
              child: value
                  ? Icon(
                      AppIcons.check,
                      size: 15,
                      color: colors.primaryForeground,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// Pill switch: black track when on.
class AppSwitch extends StatelessWidget {
  const AppSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: onChanged == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onChanged!(!value);
              },
        child: SizedBox(
          width: 52,
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 46,
              height: 28,
              padding: const EdgeInsets.all(3),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              decoration: BoxDecoration(
                color: value ? colors.primary : colors.border,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: value ? colors.primaryForeground : Colors.white,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row that toggles a check box; the whole row is the target.
class AppCheckTile extends StatelessWidget {
  const AppCheckTile({
    super.key,
    required this.value,
    required this.onChanged,
    this.title,
    this.subtitle,
    this.secondary,
    this.contentPadding,
    // Accepted for call-site compatibility; the box always leads.
    this.controlAffinity,
  });

  final bool value;
  final ValueChanged<bool?>? onChanged;
  final Widget? title;
  final Widget? subtitle;
  final Widget? secondary;
  final EdgeInsetsGeometry? contentPadding;
  final Object? controlAffinity;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: value,
    child: AppListTile(
      contentPadding:
          contentPadding ??
          const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      onTap: onChanged == null ? null : () => onChanged!(!value),
      leading: ExcludeSemantics(
        child: AppCheckbox(value: value, onChanged: onChanged),
      ),
      title: title,
      subtitle: subtitle,
      trailing: secondary,
    ),
  );
}

/// A row that toggles a switch.
class AppSwitchTile extends StatelessWidget {
  const AppSwitchTile({
    super.key,
    required this.value,
    required this.onChanged,
    this.title,
    this.contentPadding,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget? title;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) => AppListTile(
    contentPadding: contentPadding ?? EdgeInsets.zero,
    onTap: onChanged == null ? null : () => onChanged!(!value),
    title: title,
    trailing: AppSwitch(value: value, onChanged: onChanged),
  );
}
