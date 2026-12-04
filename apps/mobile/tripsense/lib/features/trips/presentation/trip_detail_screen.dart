import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/ui/plain_text.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../data/trips_repository_impl.dart';
import '../domain/trips.dart';
import 'add_item_sheet.dart';
import 'create_trip_screen.dart';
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
            icon: const Icon(Icons.group_outlined),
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
                  child: Text(l10n.tripEditTitle),
                ),
                PopupMenuItem(
                  value: _TripAction.tools,
                  child: Text(l10n.toolsOpen),
                ),
                PopupMenuItem(
                  value: _TripAction.budget,
                  child: Text(l10n.tripDetailBudget),
                ),
                PopupMenuItem(
                  value: _TripAction.clone,
                  child: Text(l10n.tripDetailClone),
                ),
                PopupMenuItem(
                  value: _TripAction.share,
                  child: Text(l10n.tripDetailShare),
                ),
                PopupMenuItem(
                  value: _TripAction.community,
                  child: Text(l10n.tripDetailShareCommunity),
                ),
                if (trip.status != TripStatus.confirmed)
                  PopupMenuItem(
                    value: _TripAction.confirm,
                    child: Text(l10n.tripConfirmTrip),
                  ),
                if (trip.status != TripStatus.cancelled)
                  PopupMenuItem(
                    value: _TripAction.cancel,
                    child: Text(l10n.tripCancelTrip),
                  ),
                PopupMenuItem(
                  value: _TripAction.delete,
                  child: Text(l10n.tripDelete),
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
              if (trip != null) TripCard(trip: trip, onTap: () {}),
              if (!data.canEdit)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: Text(
                    l10n.tripReadOnly,
                    style: TextStyle(color: context.colors.mutedForeground),
                  ),
                ),
              const SizedBox(height: AppSpacing.xl),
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
              Expanded(
                child: Text(
                  '${l10n.tripDayLabel(day.dayNumber)} · ${formatDate(day.date)}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (canEdit)
                IconButton(
                  key: Key('add-item-${day.id}'),
                  tooltip: l10n.tripAddItem,
                  icon: const Icon(Icons.add_circle_outline),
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
                elevation: 4,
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
                  ),
              ],
            )
          else
            for (final item in day.items)
              _ItemTile(tripId: tripId, item: item, canEdit: canEdit),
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
  });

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

    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(itemTypeIcon(item.type), color: colors.mutedForeground),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    decoration: inactive ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (time.isNotEmpty)
                  Text(
                    time,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.mutedForeground,
                    ),
                  ),
                if (item.placeAddress != null)
                  Text(
                    item.placeAddress!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.mutedForeground,
                    ),
                  ),
                if (item.notes != null)
                  Text(
                    plainText(item.notes!),
                    style: theme.textTheme.bodySmall,
                  ),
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
                  Icons.drag_indicator,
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
                  child: Text(l10n.tripItemEdit),
                ),
                if (item.status != ItineraryItemStatus.done)
                  PopupMenuItem(
                    value: _ItemAction.done,
                    child: Text(l10n.tripItemMarkDone),
                  ),
                if (item.status != ItineraryItemStatus.planned)
                  PopupMenuItem(
                    value: _ItemAction.planned,
                    child: Text(l10n.tripItemMarkPlanned),
                  ),
                if (item.status != ItineraryItemStatus.skipped)
                  PopupMenuItem(
                    value: _ItemAction.skip,
                    child: Text(l10n.tripItemSkip),
                  ),
                PopupMenuItem(
                  value: _ItemAction.delete,
                  child: Text(l10n.tripItemDelete),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
