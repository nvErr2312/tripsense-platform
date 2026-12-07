import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../places/data/places_repository_impl.dart';
import '../../places/domain/place.dart';
import '../domain/item_places.dart';

final _cafeKind = RegExp('cafe|coffee', caseSensitive: false);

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
      final gate = ref.watch(_gateProvider);
      Place? saved;
      Place? hit;
      try {
        await gate.run(() async {
          // The same source as the web: the stored copy first, then by name.
          final id = query.placeRef;
          if (id != null && id.isNotEmpty) {
            try {
              saved = (await repo.snapshots([id])).firstOrNull;
            } on Object {
              // The search below still gets its chance; ask again next time.
              link.close();
            }
          }
          if (saved?.coverUrl == null && query.name.isNotEmpty) {
            final preset = presetFor(query.destination);
            final found = (await repo.search(
              query: '${query.name} ${query.destination}',
              near: preset == null ? null : GeoPoint(preset.lat, preset.lng),
              limit: 1,
            )).firstOrNull;
            if (found != null && isInDestination(found, query.destination)) {
              hit = found;
            }
          }
        });
      } on Object {
        // Whatever was already found is still shown; ask again next time.
        link.close();
        if (saved == null && snapshot == null) return null;
      }
      return ItemPlace(
        photoUrl: saved?.coverUrl ?? hit?.coverUrl,
        location: snapshot ?? saved?.location ?? hit?.location,
        rating: saved?.rating ?? hit?.rating,
        isCafe: (saved ?? hit)?.categories.any(_cafeKind.hasMatch) ?? false,
      );
    }, retry: (_, _) => null);
