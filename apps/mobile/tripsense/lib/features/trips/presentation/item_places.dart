import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../places/data/places_repository_impl.dart';
import '../../places/domain/place.dart';
import '../domain/item_places.dart';

/// At most this many place lookups run at once, to spare the provider quota.
const _maxLookups = 3;

class _Gate {
  int _running = 0;
  final _waiting = Queue<Completer<void>>();

  Future<T> run<T>(Future<T> Function() action) async {
    if (_running >= _maxLookups) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _running++;
    }
    try {
      return await action();
    } finally {
      if (_waiting.isEmpty) {
        _running--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }
}

final _gateProvider = Provider((ref) => _Gate());

/// Photo and position of one itinerary item, kept for the whole session. A
/// failed lookup answers null (the screen keeps its icon) and may be retried.
final itemPlaceProvider = FutureProvider.autoDispose
    .family<ItemPlace?, ItemPlaceQuery>((ref, query) async {
      final repo = ref.watch(placesRepositoryProvider);
      final snapshot = query.lat == null || query.lng == null
          ? null
          : GeoPoint(query.lat!, query.lng!);
      final link = ref.keepAlive();
      try {
        return await ref.watch(_gateProvider).run(() async {
          Place? place;
          final id = query.placeRef;
          if (id != null && id.isNotEmpty) {
            place = await repo.details(id, name: query.name);
          } else if (query.name.isNotEmpty) {
            final preset = presetFor(query.destination);
            final hits = await repo.search(
              query: '${query.name} ${query.destination}',
              near: preset == null ? null : GeoPoint(preset.lat, preset.lng),
              limit: 1,
            );
            final hit = hits.firstOrNull;
            if (hit != null && isInDestination(hit, query.destination)) {
              place = hit;
            }
          }
          return ItemPlace(
            photoUrl: place?.coverUrl,
            location: snapshot ?? place?.location,
          );
        });
      } on Object {
        link.close();
        return snapshot == null ? null : ItemPlace(location: snapshot);
      }
    }, retry: (_, _) => null);
