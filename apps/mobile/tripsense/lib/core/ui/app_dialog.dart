import 'package:flutter/material.dart';

import '../../app/design/app_tokens.dart';

/// The app's dialog: a rounded card with full-width actions. The last action
/// is the main one and is drawn filled; the others stay quiet. Same shape as
/// [AlertDialog] so call sites only swap the name.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    this.title,
    this.content,
    this.actions = const [],
  });

  final Widget? title;
  final Widget? content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final insets = MediaQuery.viewInsetsOf(context);
    ButtonStyle quiet() => TextButton.styleFrom(
      foregroundColor: colors.foreground,
      minimumSize: const Size.fromHeight(48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        side: BorderSide(color: colors.border),
      ),
    );
    ButtonStyle main() => TextButton.styleFrom(
      foregroundColor: colors.primaryForeground,
      backgroundColor: colors.primary,
      disabledBackgroundColor: colors.primary.withValues(alpha: 0.35),
      disabledForegroundColor: colors.primaryForeground,
      minimumSize: const Size.fromHeight(48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
    );

    return AnimatedPadding(
      duration: const Duration(milliseconds: 120),
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + insets.bottom),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Material(
            color: colors.card,
            surfaceTintColor: Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.xxl),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (title != null)
                    DefaultTextStyle.merge(
                      style: theme.textTheme.titleLarge,
                      child: title!,
                    ),
                  if (content != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Flexible(
                      child: SingleChildScrollView(
                        child: DefaultTextStyle.merge(
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.mutedForeground,
                          ),
                          child: content!,
                        ),
                      ),
                    ),
                  ],
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xl),
                    Row(
                      children: [
                        for (var i = 0; i < actions.length; i++) ...[
                          if (i > 0) const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: TextButtonTheme(
                              data: TextButtonThemeData(
                                style: i == actions.length - 1
                                    ? main()
                                    : quiet(),
                              ),
                              child: FilledButtonTheme(
                                data: FilledButtonThemeData(style: main()),
                                child: actions[i],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
