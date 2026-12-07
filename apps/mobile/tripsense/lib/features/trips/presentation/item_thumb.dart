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
  });

  static const size = 64.0;

  final ItineraryItem item;
  final String? destination;
  final Widget fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
