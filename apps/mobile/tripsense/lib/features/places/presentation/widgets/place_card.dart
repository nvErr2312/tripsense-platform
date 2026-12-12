import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../app/design/app_tokens.dart';
import '../../../../core/ui/app_card.dart';
import '../../../../core/ui/app_icons.dart';
import '../../../../core/ui/scene_art.dart';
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

/// The place's photo, or a drawn scene for its category (most places have no
/// approved photo yet). [compact] draws the small thumbnail version.
class PlaceImage extends StatelessWidget {
  const PlaceImage({
    super.key,
    required this.place,
    this.aspectRatio = 16 / 10,
    this.compact = false,
  });

  final Place place;
  final double aspectRatio;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final url = place.coverUrl;
    final fallback = PlaceArt(place: place, compact: compact);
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

/// Sky, sun and two hills, coloured by category: orange for sights, deep
/// orange for food, coffee brown for cafes, sunset for stays. The category icon
/// sits in a white disc so the card still says what the place is.
class PlaceArt extends StatelessWidget {
  const PlaceArt({super.key, required this.place, this.compact = false});

  final Place place;
  final bool compact;

  /// Whether the top of the scene is dark enough to need light status icons.
  static bool darkTop(Place place) =>
      placeCategoryOf(place) == PlaceCategory.stay;

  static SceneColors _scene(PlaceCategory? category) => switch (category) {
    PlaceCategory.food => const SceneColors(
      Color(0xFFFFD6B8),
      Color(0xFFFFF1E7),
      Color(0xFFEA580C),
      Color(0xFF9A3412),
    ),
    PlaceCategory.cafe => const SceneColors(
      Color(0xFFEBD9C6),
      Color(0xFFF8F0E6),
      Color(0xFFB45309),
      Color(0xFF5B2A0C),
    ),
    PlaceCategory.stay => const SceneColors(
      Color(0xFF7C2D12),
      Color(0xFFFDBA74),
      Color(0xFF5B2A0C),
      Color(0xFF262626),
    ),
    _ => const SceneColors(
      Color(0xFFFDBA74),
      Color(0xFFFFF1E7),
      Color(0xFFF97316),
      Color(0xFFC2410C),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final scene = _scene(placeCategoryOf(place));
    final disc = compact ? 40.0 : 52.0;
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: ScenePainter(scene, place.id.hashCode)),
        Positioned(
          left: compact ? 0 : AppSpacing.md,
          right: compact ? 0 : null,
          bottom: compact ? null : AppSpacing.md,
          top: compact ? 0 : null,
          child: Align(
            alignment: compact ? Alignment.center : Alignment.bottomLeft,
            child: Container(
              width: disc,
              height: disc,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: Icon(
                placeIcon(place),
                size: disc * 0.5,
                color: const Color(0xFFC2410C),
              ),
            ),
          ),
        ),
      ],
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
            child: PlaceImage(place: place, aspectRatio: 1, compact: true),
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
