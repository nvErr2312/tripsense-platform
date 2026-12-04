import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../app/design/app_tokens.dart';
import '../../../../core/ui/app_icons.dart';
import '../../../../l10n/gen/app_localizations.dart';
import '../../domain/opening_hours.dart';
import '../../domain/place.dart';

/// Photo with a gradient + name fallback (most places have no approved photo yet).
class PlaceImage extends StatelessWidget {
  const PlaceImage({
    super.key,
    required this.place,
    this.aspectRatio = 16 / 10,
  });

  final Place place;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final url = place.coverUrl;
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: url == null
          ? _Fallback(name: place.name)
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              memCacheWidth: 900,
              placeholder: (_, _) => _Fallback(name: place.name),
              errorWidget: (_, _, _) => _Fallback(name: place.name),
            ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppGradients.hero),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Text(
        name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class RatingRow extends StatelessWidget {
  const RatingRow({super.key, required this.place});

  final Place place;

  @override
  Widget build(BuildContext context) {
    if (!place.hasRating) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final style = Theme.of(context).textTheme.bodyMedium;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(AppIcons.starFill, size: 18, color: colors.amber),
        const SizedBox(width: 2),
        Text(
          place.rating!.toStringAsFixed(1),
          style: style?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (place.ratingCount != null) ...[
          const SizedBox(width: 4),
          Text(
            l10n.placeReviewsCount(place.ratingCount!),
            style: style?.copyWith(color: colors.mutedForeground),
          ),
        ],
      ],
    );
  }
}

class PlaceCard extends StatelessWidget {
  const PlaceCard({
    super.key,
    required this.place,
    required this.onTap,
    this.trailing,
  });

  final Place place;
  final VoidCallback onTap;

  /// Overlay in the photo's top-right corner (e.g. the save heart).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final l10n = AppLocalizations.of(context);
    final today = todayOpeningHours(place.openingHours, DateTime.now());
    final category = place.categoryLabel;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card + 4),
        boxShadow: AppShadows.soft,
      ),
      child: Material(
        color: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card + 4),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  PlaceImage(place: place, aspectRatio: 4 / 3),
                  // Darkens only the lower part so the name stays readable.
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0.45, 1],
                            colors: [Color(0x00000000), Color(0xD9140A05)],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: AppSpacing.lg,
                    right: AppSpacing.lg,
                    bottom: AppSpacing.md,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          place.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        if (place.address != null)
                          Text(
                            place.address!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.88),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null)
                    Positioned(
                      right: AppSpacing.md,
                      top: AppSpacing.md,
                      child: trailing!,
                    ),
                  if (category != null)
                    Positioned(
                      left: AppSpacing.md,
                      top: AppSpacing.md,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          category,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.primaryForeground,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (place.hasRating || today != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      if (place.hasRating) RatingRow(place: place),
                      const SizedBox(width: AppSpacing.md),
                      if (today != null)
                        Expanded(
                          child: Text(
                            l10n.placeOpenToday(today),
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.emerald,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact horizontal card shown over the map for the selected pin.
class PlaceMiniCard extends StatelessWidget {
  const PlaceMiniCard({
    super.key,
    required this.place,
    required this.onTap,
    this.trailing,
  });

  final Place place;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    return Material(
      color: colors.card,
      elevation: 4,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            SizedBox(
              width: 96,
              height: 96,
              child: PlaceImage(place: place, aspectRatio: 1),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      place.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (place.hasRating) RatingRow(place: place),
                    if (place.address != null)
                      Text(
                        place.address!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.mutedForeground,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
