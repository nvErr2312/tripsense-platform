import 'package:flutter/material.dart';

import '../../../../app/design/app_tokens.dart';
import '../../../../core/ui/app_icons.dart';
import '../../../../l10n/gen/app_localizations.dart';
import '../../domain/destinations.dart';

/// The sunset panel on top of Explore: greeting, where, and search. Its lower
/// edge is a wave, after the river the city is built around.
class ExploreHero extends StatelessWidget {
  const ExploreHero({
    super.key,
    required this.name,
    required this.destination,
    required this.onPickDestination,
    required this.mapMode,
    required this.onToggleMap,
    required this.search,
    this.compact = false,
  });

  final String? name;
  final String destination;
  final VoidCallback onPickDestination;
  final bool mapMode;
  final VoidCallback onToggleMap;
  final Widget search;

  /// Map and suggestion modes drop the greeting to give them room.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ClipPath(
      clipper: const _WaveClipper(),
      child: Container(
        decoration: const BoxDecoration(gradient: AppGradients.hero),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.lg,
          AppSpacing.page,
          AppSpacing.xxl + AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!compact) ...[
              if (name != null && name!.isNotEmpty)
                Text(
                  l10n.exploreGreeting(name!),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
              Text(
                l10n.exploreHeroTitle,
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            Row(
              children: [
                _HeroPill(
                  key: const Key('destination-pill'),
                  icon: AppIcons.mapPinFill,
                  label: destination,
                  trailing: AppIcons.caretDown,
                  onTap: onPickDestination,
                ),
                const Spacer(),
                _HeroPill(
                  key: const Key('map-toggle'),
                  icon: mapMode
                      ? AppIcons.listBullets
                      : AppIcons.mapTrifoldFill,
                  label: mapMode ? l10n.exploreShowList : l10n.exploreShowMap,
                  onTap: onToggleMap,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            search,
          ],
        ),
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final IconData? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.22),
    shape: const StadiumBorder(),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: Colors.white),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (trailing != null) Icon(trailing, size: 18, color: Colors.white),
          ],
        ),
      ),
    ),
  );
}

class _WaveClipper extends CustomClipper<Path> {
  const _WaveClipper();

  @override
  Path getClip(Size size) {
    const dip = 24.0;
    final w = size.width;
    final h = size.height;
    return Path()
      ..lineTo(0, h - dip)
      ..quadraticBezierTo(w * 0.25, h + 4, w * 0.5, h - dip * 0.6)
      ..quadraticBezierTo(w * 0.75, h - dip * 1.4, w, h - dip * 0.2)
      ..lineTo(w, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Category switcher as round icon tiles, each with its own colour.
class ExploreCategories extends StatelessWidget {
  const ExploreCategories({
    super.key,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final ExploreTab selected;
  final String Function(ExploreTab) label;
  final ValueChanged<ExploreTab> onSelected;

  static (IconData, Color) _style(ExploreTab tab) => switch (tab) {
    ExploreTab.forYou => (AppIcons.fireFill, Color(0xFFD9480F)),
    ExploreTab.food => (AppIcons.forkKnifeFill, Color(0xFFD9304F)),
    ExploreTab.cafes => (AppIcons.coffeeFill, Color(0xFF9C5B21)),
    ExploreTab.stays => (AppIcons.buildingsFill, Color(0xFF0E7C9B)),
    ExploreTab.attractions => (AppIcons.umbrellaFill, Color(0xFF0E8F6E)),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final tab in ExploreTab.values)
            Expanded(
              child: InkWell(
                key: Key('tab-${tab.name}'),
                borderRadius: BorderRadius.circular(AppRadius.xl),
                onTap: () => onSelected(tab),
                child: Semantics(
                  button: true,
                  selected: tab == selected,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: tab == selected
                                ? _style(tab).$2
                                : _style(tab).$2.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Icon(
                            _style(tab).$1,
                            color: tab == selected
                                ? Colors.white
                                : _style(tab).$2,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label(tab),
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: tab == selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: tab == selected
                                ? colors.foreground
                                : colors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
