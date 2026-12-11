import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/app_tokens.dart';
import 'app_icons.dart';

/// The app's filter / choice chip. Black when selected, outlined otherwise.
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onSelected,
    this.avatar,
    this.onDeleted,
    // Accepted for call-site compatibility; the look is fixed.
    this.showCheckmark,
    this.labelStyle,
    this.visualDensity,
  });

  final Widget label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final Widget? avatar;
  final VoidCallback? onDeleted;
  final bool? showCheckmark;
  final TextStyle? labelStyle;
  final VisualDensity? visualDensity;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground = selected ? colors.primaryForeground : colors.foreground;
    final enabled = onSelected != null;
    final radius = BorderRadius.circular(AppRadius.pill);
    return Semantics(
      button: enabled,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  onSelected!(!selected);
                }
              : null,
          child: Padding(
            // 44px touch height around a 36px chip.
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              height: 36,
              padding: EdgeInsets.only(
                left: avatar == null ? 14 : 10,
                right: onDeleted == null ? 14 : 6,
              ),
              decoration: BoxDecoration(
                color: selected ? colors.primary : colors.card,
                borderRadius: radius,
                border: Border.all(
                  color: selected ? colors.primary : colors.border,
                ),
              ),
              child: IconTheme.merge(
                data: IconThemeData(size: 16, color: foreground),
                child: DefaultTextStyle.merge(
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: enabled || selected
                        ? foreground
                        : colors.mutedForeground,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (avatar != null) ...[
                        avatar!,
                        const SizedBox(width: 6),
                      ],
                      Flexible(child: label),
                      if (onDeleted != null)
                        InkResponse(
                          onTap: onDeleted,
                          radius: 16,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              AppIcons.x,
                              size: 14,
                              color: foreground,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
