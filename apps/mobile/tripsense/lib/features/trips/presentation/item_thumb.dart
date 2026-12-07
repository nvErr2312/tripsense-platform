import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/app_tokens.dart';
import '../domain/item_places.dart';
import '../domain/trips.dart';
import 'item_places.dart';

/// The item's photo; [fallback] (the type icon) while loading or without one.
class ItemThumb extends ConsumerWidget {
  const ItemThumb({
    super.key,
    required this.item,
    required this.destination,
    required this.fallback,
    this.number,
  });

  static const size = 64.0;

  final ItineraryItem item;
  final String? destination;
  final Widget fallback;

  /// The place's number within its day, as on the map.
  final int? number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thumb = _picture(ref);
    final order = number;
    if (order == null) return thumb;
    final colors = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        thumb,
        Positioned(
          left: -6,
          top: -6,
          child: Container(
            key: Key('item-number-${item.id}'),
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primary,
              shape: BoxShape.circle,
              border: Border.all(color: colors.surface, width: 2),
            ),
            child: Text(
              '$order',
              style: TextStyle(
                color: colors.onPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _picture(WidgetRef ref) {
    final where = destination;
    final url = where == null || !hasPlace(item.type)
        ? null
        : ref
              .watch(itemPlaceProvider(itemPlaceQuery(item, where)))
              .value
              ?.photoUrl;
    final plain = SizedBox.square(
      dimension: size,
      child: Center(child: fallback),
    );
    if (url == null) return plain;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: CachedNetworkImage(
          key: Key('item-photo-${item.id}'),
          imageUrl: url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          memCacheWidth: 256,
          placeholder: (_, _) => plain,
          errorWidget: (_, _, _) => plain,
        ),
      ),
    );
  }
}
