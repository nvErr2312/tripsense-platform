import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/design/app_tokens.dart';
import '../../../../app/routes.dart';
import '../../../../core/ui/app_icons.dart';
import '../../../../core/ui/app_tiles.dart';
import '../../../../core/ui/state_views.dart';
import '../../../../l10n/gen/app_localizations.dart';
import '../../../trips/data/trips_repository_impl.dart';
import '../../../trips/domain/trips.dart';
import '../../../trips/presentation/trip_labels.dart';
import '../../../trips/presentation/trips_controller.dart';
import '../../data/location_service.dart';
import '../../domain/place.dart';
import '../../domain/place_tools.dart';

/// Device position, resolved once per place screen. Null when unavailable.
final currentLocationProvider = FutureProvider.autoDispose<GeoPoint?>(
  (ref) => ref.read(locationServiceProvider).current(prompt: false),
);

/// Opens turn-by-turn directions in the maps app.
Future<void> openDirections(
  BuildContext context,
  WidgetRef ref,
  Place place,
) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  // Asking for permission only now, when the user actually wants directions.
  final from =
      ref.read(currentLocationProvider).value ??
      await ref.read(locationServiceProvider).current();
  final uri = directionsUri(place, from: from);
  var opened = false;
  if (uri != null) {
    try {
      opened = await ref.read(uriLauncherProvider)(uri);
    } on Object {
      opened = false;
    }
  }
  if (!opened) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.placeDirectionsFailed)));
  }
}

/// Distance line ("2.4 km away") or a hint when location is off.
class PlaceDistance extends ConsumerWidget {
  const PlaceDistance({super.key, required this.place});

  final Place place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = place.location;
    if (target == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final location = ref.watch(currentLocationProvider);
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: colors.mutedForeground);

    return location.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (from) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Row(
          children: [
            Icon(
              AppIcons.navigationArrow,
              size: 18,
              color: colors.mutedForeground,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                key: const Key('place-distance'),
                from == null
                    ? l10n.placeLocationOff
                    : l10n.placeDistanceAway(
                        formatDistance(distanceMeters(from, target)),
                      ),
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Swipeable photos; tap opens the full-screen viewer.
class PlaceGallery extends StatefulWidget {
  const PlaceGallery({super.key, required this.photos, required this.fallback});

  final List<String> photos;
  final Widget fallback;

  @override
  State<PlaceGallery> createState() => _PlaceGalleryState();
}

class _PlaceGalleryState extends State<PlaceGallery> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    if (photos.isEmpty) return widget.fallback;
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          key: const Key('place-gallery'),
          itemCount: photos.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) => GestureDetector(
            onTap: () => showPhotoViewer(context, photos, initial: i),
            child: CachedNetworkImage(
              imageUrl: photos[i],
              fit: BoxFit.cover,
              memCacheWidth: 1200,
              placeholder: (_, _) => widget.fallback,
              errorWidget: (_, _, _) => widget.fallback,
            ),
          ),
        ),
        if (photos.length > 1)
          Positioned(
            bottom: AppSpacing.xl + 8,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < photos.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _index ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(
                          alpha: i == _index ? 1 : 0.6,
                        ),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

Future<void> showPhotoViewer(
  BuildContext context,
  List<String> photos, {
  int initial = 0,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => _PhotoViewer(photos: photos, initial: initial),
  ),
);

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.photos, required this.initial});

  final List<String> photos;
  final int initial;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final PageController _controller = PageController(
    initialPage: widget.initial,
  );
  late int _index = widget.initial;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_index + 1} / ${widget.photos.length}'),
        leading: IconButton(
          key: const Key('photo-viewer-close'),
          tooltip: l10n.placeClose,
          icon: const Icon(AppIcons.x),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: PageView.builder(
        key: const Key('photo-viewer'),
        controller: _controller,
        itemCount: widget.photos.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) => InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: Center(
            child: CachedNetworkImage(
              imageUrl: widget.photos[i],
              fit: BoxFit.contain,
              errorWidget: (_, _, _) =>
                  const Icon(AppIcons.imageBroken, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet to put [place] into one of the user's trips (or a new one).
Future<void> showAddToTripSheet(BuildContext context, Place place) =>
    showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddToTripSheet(place: place),
    );

class _AddToTripSheet extends ConsumerStatefulWidget {
  const _AddToTripSheet({required this.place});

  final Place place;

  @override
  ConsumerState<_AddToTripSheet> createState() => _AddToTripSheetState();
}

class _AddToTripSheetState extends ConsumerState<_AddToTripSheet> {
  Set<String>? _member; // trip ids that already hold the place
  Object? _loadError;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _loadMemberships();
  }

  Future<void> _loadMemberships() async {
    try {
      final map = await ref.read(tripsRepositoryProvider).placeMemberships([
        widget.place.id,
      ]);
      if (!mounted) return;
      setState(() => _member = {...?map[widget.place.id]});
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e);
    }
  }

  Future<void> _toggle(Trip trip) async {
    final member = _member;
    if (member == null || _busy.contains(trip.id)) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(tripsRepositoryProvider);
    final has = member.contains(trip.id);
    setState(() => _busy.add(trip.id));
    try {
      if (has) {
        await repo.removePlace(trip.id, widget.place.id);
      } else {
        await repo.addPlace(trip.id, widget.place.id);
      }
      if (!mounted) return;
      setState(() {
        has ? member.remove(trip.id) : member.add(trip.id);
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            has
                ? l10n.placeRemovedFromTrip(trip.name)
                : l10n.placeAddedToTrip(trip.name),
          ),
        ),
      );
    } on Object catch (e) {
      if (mounted) showFailureSnack(context, e);
    } finally {
      if (mounted) setState(() => _busy.remove(trip.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final trips = ref.watch(tripsControllerProvider);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.7;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                0,
                AppSpacing.page,
                AppSpacing.sm,
              ),
              child: Text(
                l10n.placeChooseTrip,
                style: theme.textTheme.titleLarge,
              ),
            ),
            AppListTile(
              key: const Key('add-to-new-trip'),
              leading: const CircleAvatar(child: Icon(AppIcons.plus)),
              title: Text(l10n.placeNewTrip),
              onTap: () {
                Navigator.of(context).pop();
                context.push(Routes.tripNew);
              },
            ),
            Flexible(
              child: trips.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: LoadingView(),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Center(child: Text(l10n.errUnknown)),
                ),
                data: (page) {
                  if (page.items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Center(child: Text(l10n.placeNoTrips)),
                    );
                  }
                  if (_loadError != null) {
                    return Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Center(child: Text(l10n.errUnknown)),
                    );
                  }
                  final member = _member;
                  return ListView(
                    shrinkWrap: true,
                    children: [
                      for (final trip in page.items)
                        AppListTile(
                          key: Key('add-to-trip-${trip.id}'),
                          leading: const Icon(AppIcons.suitcaseRolling),
                          title: Text(
                            trip.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(trip.destinationName),
                          enabled: member != null && !_busy.contains(trip.id),
                          trailing: member == null || _busy.contains(trip.id)
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : (member.contains(trip.id)
                                    ? Icon(
                                        AppIcons.checkCircleFill,
                                        key: Key('in-trip-${trip.id}'),
                                        color: context.colors.emerald,
                                      )
                                    : const Icon(AppIcons.plusCircle)),
                          onTap: () => _toggle(trip),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
