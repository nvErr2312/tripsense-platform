import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/color_tiles.dart';
import '../../../core/ui/destination_cover.dart';
import '../../../core/ui/plain_text.dart';
import '../../../core/ui/sections.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../data/trips_repository_impl.dart';
import '../domain/item_places.dart';
import '../domain/trips.dart';
import 'add_item_sheet.dart';
import 'create_trip_screen.dart';
import 'item_thumb.dart';
import 'trip_clone.dart';
import 'trip_labels.dart';
import 'trip_members_sheet.dart';
import 'trips_controller.dart';
import 'trips_screen.dart' show TripCard;

enum _TripAction {
  edit,
  tools,
  budget,
  clone,
  share,
  community,
  confirm,
  cancel,
  delete,
}

/// Trip header + itinerary by day. [initial] paints the header immediately
/// while the fresh trip loads.
class TripDetailScreen extends ConsumerWidget {
  const TripDetailScreen({super.key, required this.tripId, this.initial});

  final String tripId;
  final Trip? initial;

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    _TripAction action,
    Trip trip,
  ) async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(tripsControllerProvider.notifier);
    if (action == _TripAction.edit) {
      final saved = await Navigator.of(context, rootNavigator: true).push<bool>(
        MaterialPageRoute(builder: (_) => CreateTripScreen(trip: trip)),
      );
      if (saved == true) {
        ref
          ..invalidate(tripProvider(trip.id))
          ..invalidate(itineraryControllerProvider(trip.id))
          ..invalidate(tripsControllerProvider);
      }
      return;
    }
    if (action == _TripAction.tools) {
      await context.push(Routes.tripTools(trip.id));
      return;
    }
    if (action == _TripAction.budget) {
      await context.push(Routes.tripBudget(trip.id), extra: trip);
      return;
    }
    if (action == _TripAction.clone) {
      try {
        final copy = await cloneTrip(
          ref.read(tripsRepositoryProvider),
          trip,
          name: '${trip.name} (2)',
        );
        ref.invalidate(tripsControllerProvider);
        if (!context.mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.tripCloneDone)));
        await context.push(Routes.trip(copy.id), extra: copy);
      } on Object catch (e) {
        if (context.mounted) showFailureSnack(context, e);
      }
      return;
    }
    if (action == _TripAction.community) {
      await context.push(Routes.communityCompose, extra: trip);
      return;
    }
    if (action == _TripAction.share) {
      final days = ref.read(itineraryControllerProvider(trip.id)).value?.days;
      final buffer = StringBuffer('${trip.name} — ${trip.destinationName}');
      for (final day in days ?? const <ItineraryDay>[]) {
        buffer.write('\n\n${day.date}');
        for (final item in day.items) {
          final time = item.startTime == null ? '' : '${item.startTime} ';
          buffer.write('\n- $time${item.title}');
        }
      }
      await SharePlus.instance.share(
        ShareParams(text: buffer.toString(), subject: trip.name),
      );
      return;
    }
    try {
      switch (action) {
        case _TripAction.edit ||
            _TripAction.tools ||
            _TripAction.budget ||
            _TripAction.clone ||
            _TripAction.share ||
            _TripAction.community:
          return;
        case _TripAction.delete:
          final ok = await _confirm(
            context,
            l10n.tripDelete,
            l10n.tripDeleteHint,
            l10n.commonDelete,
          );
          if (ok != true) return;
          await ref.read(tripsRepositoryProvider).delete(trip.id);
          repo.remove(trip.id);
          // Opened from a link or after creation there may be nothing to pop.
          if (context.mounted) {
            context.canPop() ? context.pop() : context.go(Routes.trips);
          }
        case _TripAction.confirm || _TripAction.cancel:
          await ref
              .read(tripsRepositoryProvider)
              .update(
                trip.id,
                status: action == _TripAction.confirm
                    ? TripStatus.confirmed
                    : TripStatus.cancelled,
              );
          ref
            ..invalidate(tripProvider(trip.id))
            ..invalidate(tripsControllerProvider);
      }
    } on Object catch (e) {
      if (context.mounted) showFailureSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final fresh = ref.watch(tripProvider(tripId));
    final trip = fresh.value ?? initial;
    final itinerary = ref.watch(itineraryControllerProvider(tripId));
    final canEdit = itinerary.value?.canEdit ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(trip?.name ?? ''),
        actions: [
          IconButton(
            key: const Key('trip-members'),
            tooltip: l10n.tripMembers,
            icon: const Icon(AppIcons.users),
            onPressed: trip == null
                ? null
                : () => showTripMembersSheet(context, trip.id),
          ),
          if (trip != null && itinerary.value?.canManageMembers == true)
            PopupMenuButton<_TripAction>(
              key: const Key('trip-menu'),
              onSelected: (a) => _onAction(context, ref, a, trip),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _TripAction.edit,
                  child: MenuLabel(AppIcons.pencilSimple, l10n.tripEditTitle),
                ),
                PopupMenuItem(
                  value: _TripAction.tools,
                  child: MenuLabel(AppIcons.listChecks, l10n.toolsOpen),
                ),
                PopupMenuItem(
                  value: _TripAction.budget,
                  child: MenuLabel(AppIcons.wallet, l10n.tripDetailBudget),
                ),
                PopupMenuItem(
                  value: _TripAction.clone,
                  child: MenuLabel(AppIcons.copy, l10n.tripDetailClone),
                ),
                PopupMenuItem(
                  value: _TripAction.share,
                  child: MenuLabel(AppIcons.shareNetwork, l10n.tripDetailShare),
                ),
                PopupMenuItem(
                  value: _TripAction.community,
                  child: MenuLabel(
                    AppIcons.chatsCircle,
                    l10n.tripDetailShareCommunity,
                  ),
                ),
                if (trip.status != TripStatus.confirmed)
                  PopupMenuItem(
                    value: _TripAction.confirm,
                    child: MenuLabel(
                      AppIcons.checkCircle,
                      l10n.tripConfirmTrip,
                    ),
                  ),
                if (trip.status != TripStatus.cancelled)
                  PopupMenuItem(
                    value: _TripAction.cancel,
                    child: MenuLabel(AppIcons.prohibit, l10n.tripCancelTrip),
                  ),
                PopupMenuItem(
                  value: _TripAction.delete,
                  child: MenuLabel(AppIcons.trash, l10n.tripDelete),
                ),
              ],
            ),
        ],
      ),
      body: itinerary.when(
        loading: () => trip == null
            ? const LoadingView()
            : ListView(
                padding: const EdgeInsets.all(AppSpacing.page),
                children: [
                  TripCard(trip: trip, onTap: () {}),
                  const SizedBox(height: AppSpacing.xl),
                  const LoadingView(),
                ],
              ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: ref
              .read(itineraryControllerProvider(tripId).notifier)
              .refresh,
        ),
        data: (data) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(tripProvider(tripId));
            await ref
                .read(itineraryControllerProvider(tripId).notifier)
                .refresh();
          },
          child: ListView(
            key: const Key('itinerary-list'),
            padding: const EdgeInsets.all(AppSpacing.page),
            children: [
              if (trip != null) ...[
                _TripHero(
                  trip: trip,
                  itemCount: data.days.fold(0, (n, d) => n + d.items.length),
                ),
                const SizedBox(height: AppSpacing.md),
                SectionCard(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  children: [
                    ShortcutRow([
                      Shortcut(
                        id: 'members',
                        icon: AppIcons.usersThree,
                        color: AppTileColors.teal,
                        label: l10n.tripDetailMembers,
                        onTap: () => showTripMembersSheet(context, trip.id),
                      ),
                      Shortcut(
                        id: 'live',
                        icon: AppIcons.broadcast,
                        color: AppTileColors.brown,
                        label: l10n.liveTitle,
                        onTap: () =>
                            context.push(Routes.tripLive(trip.id), extra: trip),
                      ),
                      if (data.canManageMembers) ...[
                        Shortcut(
                          id: 'budget',
                          icon: AppIcons.wallet,
                          color: AppTileColors.green,
                          label: l10n.tripDetailBudget,
                          onTap: () =>
                              _onAction(context, ref, _TripAction.budget, trip),
                        ),
                        Shortcut(
                          id: 'tools',
                          icon: AppIcons.listChecks,
                          color: AppTileColors.orange,
                          label: l10n.tripToolsShort,
                          onTap: () =>
                              _onAction(context, ref, _TripAction.tools, trip),
                        ),
                        Shortcut(
                          id: 'share',
                          icon: AppIcons.shareNetwork,
                          color: AppTileColors.rose,
                          label: l10n.tripShareShort,
                          onTap: () =>
                              _onAction(context, ref, _TripAction.share, trip),
                        ),
                      ],
                    ]),
                  ],
                ),
              ],
              if (!data.canEdit)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: Text(
                    l10n.tripReadOnly,
                    style: TextStyle(color: context.colors.mutedForeground),
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.tripItinerary,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              for (final day in data.days)
                _DaySection(tripId: tripId, day: day, canEdit: canEdit),
            ],
          ),
        ),
      ),
    );
  }
}

Future<bool?> _confirm(
  BuildContext context,
  String title,
  String message,
  String action,
) {
  final l10n = AppLocalizations.of(context);
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.commonCancel),
        ),
        TextButton(
          key: const Key('confirm-action'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
}

class _DaySection extends ConsumerWidget {
  const _DaySection({
    required this.tripId,
    required this.day,
    required this.canEdit,
  });

  final String tripId;
  final ItineraryDay day;
  final bool canEdit;

  /// Drops an item at [newIndex] (Flutter already adjusts the index to the
  /// post-removal position) and persists the order.
  Future<void> _onReorder(
    BuildContext context,
    WidgetRef ref,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex == newIndex) return;
    final l10n = AppLocalizations.of(context);
    final ids = [for (final item in day.items) item.id];
    ids.insert(newIndex, ids.removeAt(oldIndex));
    try {
      await ref
          .read(itineraryControllerProvider(tripId).notifier)
          .reorder(day, ids);
    } on Object catch (e) {
      if (!context.mounted) return;
      if (e is AppFailure && e.type == AppFailureType.conflict) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.tripReorderConflict)));
      } else {
        showFailureSnack(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: AppGradients.hero,
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                ),
                child: ExcludeSemantics(
                  child: Text(
                    '${day.dayNumber}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  '${l10n.tripDayLabel(day.dayNumber)} · ${formatDate(day.date)}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (canEdit)
                IconButton.filledTonal(
                  key: Key('add-item-${day.id}'),
                  tooltip: l10n.tripAddItem,
                  icon: const Icon(AppIcons.plus, size: 20),
                  onPressed: () => showAddItemSheet(context, tripId, day.id),
                ),
            ],
          ),
          if (day.items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Text(
                l10n.tripDayEmpty,
                style: TextStyle(color: colors.mutedForeground),
              ),
            ),
          if (canEdit && day.items.length > 1)
            ReorderableListView(
              key: Key('reorder-${day.id}'),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              proxyDecorator: (child, _, _) => Material(
                color: Colors.transparent,
                elevation: 0,
                child: child,
              ),
              onReorderItem: (oldIndex, newIndex) =>
                  _onReorder(context, ref, oldIndex, newIndex),
              children: [
                for (var i = 0; i < day.items.length; i++)
                  _ItemTile(
                    key: ValueKey(day.items[i].id),
                    tripId: tripId,
                    item: day.items[i],
                    canEdit: canEdit,
                    dragIndex: i,
                    number: placeNumbers(day.items)[day.items[i].id],
                  ),
              ],
            )
          else
            for (final item in day.items)
              _ItemTile(
                tripId: tripId,
                item: item,
                canEdit: canEdit,
                number: placeNumbers(day.items)[item.id],
              ),
        ],
      ),
    );
  }
}

enum _ItemAction { edit, done, planned, skip, delete }

class _ItemTile extends ConsumerWidget {
  const _ItemTile({
    super.key,
    required this.tripId,
    required this.item,
    required this.canEdit,
    this.dragIndex,
    this.number,
  });

  final int? number;
  final String tripId;
  final ItineraryItem item;
  final bool canEdit;

  /// Position inside a reorderable day; null when dragging is off.
  final int? dragIndex;

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    _ItemAction action,
  ) async {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(itineraryControllerProvider(tripId).notifier);
    try {
      switch (action) {
        case _ItemAction.edit:
          await showAddItemSheet(context, tripId, item.dayId, item: item);
        case _ItemAction.delete:
          final ok = await _confirm(
            context,
            l10n.tripItemDelete,
            l10n.tripItemDeleteHint,
            l10n.commonDelete,
          );
          if (ok == true) await notifier.deleteItem(item);
        case _ItemAction.done:
          await notifier.setStatus(item, ItineraryItemStatus.done);
        case _ItemAction.planned:
          await notifier.setStatus(item, ItineraryItemStatus.planned);
        case _ItemAction.skip:
          await notifier.setStatus(item, ItineraryItemStatus.skipped);
      }
    } on Object catch (e) {
      if (context.mounted) showFailureSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final inactive =
        item.status == ItineraryItemStatus.done ||
        item.status == ItineraryItemStatus.skipped ||
        item.status == ItineraryItemStatus.cancelled;
    final time = [
      shortTime(item.startTime),
      shortTime(item.endTime),
    ].where((t) => t.isNotEmpty).join(' – ');

    final tone = switch (item.type) {
      ItineraryItemType.place => AppTileColors.teal,
      ItineraryItemType.meal => AppTileColors.rose,
      ItineraryItemType.hotel => AppTileColors.brown,
      ItineraryItemType.flight => AppTileColors.teal,
      ItineraryItemType.transfer => AppTileColors.green,
      ItineraryItemType.activity => AppTileColors.orange,
      ItineraryItemType.note => AppTileColors.brown,
    };

    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 12, 4, 12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadows.soft,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ItemThumb(
            item: item,
            destination: ref.watch(tripProvider(tripId)).value?.destinationName,
            fallback: IconBadge(itemTypeIcon(item.type), tone),
            number: number,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (time.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tone.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      time,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: tone,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                Text(
                  item.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    decoration: inactive ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (item.placeAddress != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        Icon(
                          AppIcons.mapPin,
                          size: 14,
                          color: colors.mutedForeground,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            item.placeAddress!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.mutedForeground,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (item.notes != null) _ItemNotes(plainText(item.notes!)),
              ],
            ),
          ),
          if (canEdit && dragIndex != null)
            ReorderableDragStartListener(
              index: dragIndex!,
              child: Padding(
                key: Key('drag-handle-${item.id}'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 10,
                ),
                child: Icon(
                  AppIcons.dotsSixVertical,
                  color: colors.mutedForeground,
                ),
              ),
            ),
          if (canEdit)
            PopupMenuButton<_ItemAction>(
              key: Key('item-menu-${item.id}'),
              onSelected: (a) => _onAction(context, ref, a),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _ItemAction.edit,
                  child: MenuLabel(AppIcons.pencilSimple, l10n.tripItemEdit),
                ),
                if (item.status != ItineraryItemStatus.done)
                  PopupMenuItem(
                    value: _ItemAction.done,
                    child: MenuLabel(
                      AppIcons.checkCircle,
                      l10n.tripItemMarkDone,
                    ),
                  ),
                if (item.status != ItineraryItemStatus.planned)
                  PopupMenuItem(
                    value: _ItemAction.planned,
                    child: MenuLabel(AppIcons.clock, l10n.tripItemMarkPlanned),
                  ),
                if (item.status != ItineraryItemStatus.skipped)
                  PopupMenuItem(
                    value: _ItemAction.skip,
                    child: MenuLabel(AppIcons.prohibit, l10n.tripItemSkip),
                  ),
                PopupMenuItem(
                  value: _ItemAction.delete,
                  child: MenuLabel(AppIcons.trash, l10n.tripItemDelete),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Long notes stay two lines until the traveler asks for the rest.
class _ItemNotes extends StatefulWidget {
  const _ItemNotes(this.text);

  final String text;

  @override
  State<_ItemNotes> createState() => _ItemNotesState();
}

class _ItemNotesState extends State<_ItemNotes> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => setState(() => _open = !_open),
    child: Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        widget.text,
        maxLines: _open ? null : 2,
        overflow: _open ? null : TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ),
  );
}

/// Destination photo with the trip's key facts on it.
class _TripHero extends StatelessWidget {
  const _TripHero({required this.trip, required this.itemCount});

  final Trip trip;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: DestinationCover(
        destination: trip.destinationName,
        imageUrl: trip.coverImageUrl,
        height: 220,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              GlassChip(
                AppIcons.flag,
                displayStatusLabel(l10n, trip.displayStatus),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                trip.destinationName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                '${formatDate(trip.startDate)} – ${formatDate(trip.endDate)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  GlassChip(
                    AppIcons.calendarDots,
                    l10n.tripDaysCount(trip.dayCount),
                  ),
                  GlassChip(AppIcons.mapPin, l10n.tripStopsCount(itemCount)),
                  if (trip.travelerCount != null)
                    GlassChip(AppIcons.users, '${trip.travelerCount}'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
