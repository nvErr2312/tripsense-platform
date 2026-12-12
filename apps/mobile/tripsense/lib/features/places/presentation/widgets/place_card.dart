import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../app/design/app_tokens.dart';
import '../../../../core/ui/app_card.dart';
import '../../../../core/ui/app_icons.dart';
import '../../../../l10n/gen/app_localizations.dart';
import '../../domain/opening_hours.dart';
import '../../domain/place.dart';

/// Broad category of a place, read from the provider's free-form tags.
PlaceCategory? placeCategoryOf(Place place) {
  final tags = place.categories.join(' ').toLowerCase();
  bool has(List<String> words) => words.any(tags.contains);
  if (has(['cafe', 'coffee'])) return PlaceCategory.cafe;
  if (has(['stay', 'hotel', 'lodging', 'resort', 'hostel'])) {
    return PlaceCategory.stay;
  }
  if (has(['food', 'restaurant', 'meal', 'bar', 'bakery'])) {
    return PlaceCategory.food;
  }
  if (has(['attraction', 'museum', 'park', 'beach', 'temple', 'tourist'])) {
    return PlaceCategory.attraction;
  }
  return null;
}

IconData placeIcon(Place place) => switch (placeCategoryOf(place)) {
  PlaceCategory.food => AppIcons.forkKnife,
  PlaceCategory.cafe => AppIcons.coffee,
  PlaceCategory.stay => AppIcons.buildings,
  PlaceCategory.attraction => AppIcons.umbrellaFill,
  null => AppIcons.mapPin,
};

String? placeCategoryName(AppLocalizations l10n, Place place) =>
    switch (placeCategoryOf(place)) {
      PlaceCategory.food => l10n.exploreTabFood,
      PlaceCategory.cafe => l10n.exploreTabCafes,
      PlaceCategory.stay => l10n.exploreTabStays,
      PlaceCategory.attraction => l10n.exploreTabAttractions,
      null => place.categoryLabel,
    };

/// The place's photo, or a flat tile with its category icon when there is no
/// approved photo.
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
    final fallback = PlaceholderTile(placeIcon(place));
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: url == null
          ? fallback
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              memCacheWidth: 900,
              placeholder: (_, _) => fallback,
              errorWidget: (_, _, _) => fallback,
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
    final style = Theme.of(context).textTheme.bodySmall;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(AppIcons.starFill, size: 15, color: colors.star),
        const SizedBox(width: 3),
        Text(
          place.rating!.toStringAsFixed(1),
          style: style?.copyWith(fontWeight: FontWeight.w600),
        ),
        if (place.ratingCount != null) ...[
          const SizedBox(width: 3),
          Text(
            l10n.placeReviewsCount(place.ratingCount!),
            style: style?.copyWith(color: colors.mutedForeground),
          ),
        ],
      ],
    );
  }
}

/// Large card: the photo, or the drawn scene, above the place's facts.
class PlaceCard extends StatelessWidget {
  const PlaceCard({
    super.key,
    required this.place,
    required this.onTap,
    this.trailing,
  });

  final Place place;
  final VoidCallback onTap;

  /// Action on the card (e.g. the save heart).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // A big picture only when there is one; otherwise the facts are the card.
    if (place.coverUrl == null) {
      return PlaceRowCard(place: place, onTap: onTap, trailing: trailing);
    }
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              PlaceImage(place: place, aspectRatio: 16 / 10),
              if (trailing != null)
                Positioned(
                  right: AppSpacing.sm,
                  top: AppSpacing.sm,
                  child: trailing!,
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: _PlaceFacts(place: place),
          ),
        ],
      ),
    );
  }
}

class PlaceRowCard extends StatelessWidget {
  const PlaceRowCard({
    super.key,
    required this.place,
    required this.onTap,
    this.trailing,
  });

  final Place place;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    padding: const EdgeInsets.all(AppSpacing.sm),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.thumb),
          child: SizedBox.square(
            dimension: 88,
            child: PlaceImage(place: place, aspectRatio: 1),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: _PlaceFacts(place: place),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class _PlaceFacts extends StatelessWidget {
  const _PlaceFacts({required this.place});

  final Place place;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final l10n = AppLocalizations.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.mutedForeground,
    );
    final today = todayOpeningHours(place.openingHours, DateTime.now());
    final category = placeCategoryName(l10n, place);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          place.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 2),
        Wrap(
          spacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (place.hasRating) RatingRow(place: place),
            if (category != null) Text(category, style: muted),
          ],
        ),
        if (place.address != null)
          Text(
            place.address!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: muted,
          ),
        if (today != null)
          Text(
            l10n.placeOpenToday(today),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: muted?.copyWith(color: colors.emerald),
          ),
      ],
    );
  }
}

/// Card shown over the map for the selected pin.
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
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadius.card),
      boxShadow: AppShadows.float,
    ),
    child: PlaceRowCard(place: place, onTap: onTap, trailing: trailing),
  );
}
