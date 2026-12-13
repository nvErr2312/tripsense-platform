import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/app_tokens.dart';
import 'app_icons.dart';
import 'sections.dart';

/// "More" button that opens the actions as a sheet within thumb reach, instead
/// of a small popup in the corner. Items are given as [PopupMenuItem]s (value,
/// child, enabled, key) and drawn by the sheet itself.
class ActionMenuButton<T> extends StatelessWidget {
  const ActionMenuButton({
    super.key,
    required this.itemBuilder,
    this.onSelected,
    this.icon,
    this.child,
    this.tooltip,
    this.title,
    this.padding,
    this.offset,
    this.enabled = true,
  });

  final List<PopupMenuEntry<T>> Function(BuildContext) itemBuilder;
  final ValueChanged<T>? onSelected;
  final Widget? icon;
  final Widget? child;
  final String? tooltip;
  final String? title;
  final EdgeInsets? padding;
  final Offset? offset;
  final bool enabled;

  Future<void> _open(BuildContext context) async {
    unawaited(HapticFeedback.selectionClick());
    final picked = await showActionSheet<T>(
      context,
      items: itemBuilder(context),
      title: title,
    );
    if (picked != null) onSelected?.call(picked as T);
  }

  @override
  Widget build(BuildContext context) {
    final tooltip =
        this.tooltip ?? MaterialLocalizations.of(context).showMenuTooltip;
    if (child != null) {
      return Semantics(
        button: true,
        label: tooltip,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? () => _open(context) : null,
          child: child,
        ),
      );
    }
    return IconButton(
      tooltip: tooltip,
      padding: padding,
      onPressed: enabled ? () => _open(context) : null,
      icon: icon ?? const Icon(AppIcons.dotsThreeVertical),
    );
  }
}

/// Bottom sheet listing [items]; returns the chosen value.
Future<Object?> showActionSheet<T>(
  BuildContext context, {
  required List<PopupMenuEntry<T>> items,
  String? title,
}) => showModalBottomSheet<Object>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheetContext) {
    final theme = Theme.of(sheetContext);
    final colors = sheetContext.colors;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.75,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            0,
            AppSpacing.sm,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    0,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              for (final entry in items)
                if (entry is PopupMenuItem<T>)
                  KeyedSubtree(
                    key: entry.key,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      onTap: entry.enabled
                          ? () => Navigator.of(sheetContext).pop(entry.value)
                          : null,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 52),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: DefaultTextStyle.merge(
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: !entry.enabled
                                    ? colors.mutedForeground
                                    : _destructive(entry.child)
                                    ? colors.destructive
                                    : colors.foreground,
                              ),
                              child: IconTheme.merge(
                                data: IconThemeData(
                                  size: 22,
                                  color: _destructive(entry.child)
                                      ? colors.destructive
                                      : colors.foreground,
                                ),
                                child: entry.child ?? const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  Divider(
                    height: AppSpacing.lg,
                    indent: AppSpacing.md,
                    endIndent: AppSpacing.md,
                    color: colors.border,
                  ),
            ],
          ),
        ),
      ),
    );
  },
);

/// Deleting, cancelling and leaving read red, so they are not hit by habit.
bool _destructive(Widget? child) =>
    child is MenuLabel &&
    (child.icon == AppIcons.trash ||
        child.icon == AppIcons.prohibit ||
        child.icon == AppIcons.signOut);
