import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/app_buttons.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/destination_cover.dart';
import '../../../core/ui/page_header.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../domain/trips.dart';
import 'trip_labels.dart';
import 'trips_controller.dart';

/// "Trips" bottom tab: invitations banner + the user's trips.
class TripsScreen extends ConsumerStatefulWidget {
  const TripsScreen({super.key});

  @override
  ConsumerState<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends ConsumerState<TripsScreen> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final trips = ref.watch(tripsControllerProvider);
    final notifier = ref.read(tripsControllerProvider.notifier);

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TabHeader(
          title: l10n.tripsTitle,
          actions: [
            IconButton(
              key: const Key('open-calendar'),
              tooltip: l10n.calendarOpenCalendar,
              onPressed: () => context.push(Routes.calendar),
              icon: const Icon(AppIcons.calendarDots),
            ),
          ],
        ),
        const _InvitationsBanner(),
      ],
    );

    Widget withCreate(Widget list) => Stack(
      children: [
        list,
        Positioned(
          right: AppSpacing.page,
          bottom: AppSpacing.page,
          child: AppFab(
            key: const Key('create-trip'),
            heroTag: null,
            onPressed: () => context.push(Routes.tripNew),
            icon: const Icon(AppIcons.plus, size: 20),
            label: Text(l10n.tripsNew),
          ),
        ),
      ],
    );

    return trips.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(error: e, onRetry: notifier.refresh),
      data: (page) {
        if (page.items.isEmpty) {
          return withCreate(
            RefreshIndicator(
              onRefresh: notifier.refresh,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.page),
                children: [
                  header,
                  const SizedBox(height: AppSpacing.xxl),
                  EmptyView(
                    icon: AppIcons.suitcaseRolling,
                    message: '${l10n.tripsEmptyTitle}\n${l10n.tripsEmptyHint}',
                  ),
                ],
              ),
            ),
          );
        }
        return withCreate(
          RefreshIndicator(
            onRefresh: notifier.refresh,
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.extentAfter < 600) notifier.loadMore();
                return false;
              },
              child: ListView.separated(
                key: const Key('trips-list'),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  88,
                ),
                itemCount: page.items.length + 1,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (context, i) {
                  if (i == 0) return header;
                  final trip = page.items[i - 1];
                  // One photo per city: later trips there get a drawing.
                  final asset = destinationAsset(trip.destinationName);
                  final repeated = page.items
                      .take(i - 1)
                      .any((t) => destinationAsset(t.destinationName) == asset);
                  return TripCard(
                    trip: trip,
                    photo: !repeated,
                    onTap: () =>
                        context.push(Routes.trip(trip.id), extra: trip),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

class _InvitationsBanner extends ConsumerWidget {
  const _InvitationsBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final invitations = ref.watch(pendingInvitationsProvider).value ?? const [];
    if (invitations.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Container(
        key: const Key('invitations-banner'),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: colors.amberSoft,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.tripInvitationsBanner(invitations.length),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            for (final invitation in invitations)
              _InvitationRow(invitation: invitation),
          ],
        ),
      ),
    );
  }
}

class _InvitationRow extends ConsumerWidget {
  const _InvitationRow({required this.invitation});

  final TripInvitation invitation;

  Future<void> _respond(
    BuildContext context,
    WidgetRef ref, {
    required bool accept,
  }) async {
    try {
      await ref
          .read(pendingInvitationsProvider.notifier)
          .respond(invitation, accept: accept);
    } on Object catch (e) {
      if (context.mounted) showFailureSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.tripInvitationFrom(
                invitation.tripName,
                roleLabel(l10n, invitation.role),
              ),
            ),
          ),
          TextButton(
            key: Key('decline-${invitation.id}'),
            onPressed: () => _respond(context, ref, accept: false),
            child: Text(l10n.tripInvitationDecline),
          ),
          FilledButton(
            key: Key('accept-${invitation.id}'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => _respond(context, ref, accept: true),
            child: Text(l10n.tripInvitationAccept),
          ),
        ],
      ),
    );
  }
}

String _tripDates(Trip trip) =>
    '${formatDate(trip.startDate)} – ${formatDate(trip.endDate)}';

/// A trip: cover picture, then its facts on white.
class TripCard extends StatelessWidget {
  const TripCard({
    super.key,
    required this.trip,
    required this.onTap,
    this.photo = true,
  });

  final Trip trip;
  final VoidCallback onTap;
  final bool photo;

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DestinationCover(
          destination: trip.destinationName,
          imageUrl: trip.coverImageUrl,
          seed: trip.id,
          photo: photo,
          height: 136,
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: _Countdown(trip: trip),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: _TripFacts(trip: trip),
        ),
      ],
    ),
  );
}

/// How soon the trip starts, from its real dates; nothing once it is over.
class _Countdown extends StatelessWidget {
  const _Countdown({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final start = DateTime.tryParse(trip.startDate);
    final end = DateTime.tryParse(trip.endDate);
    if (start == null || end == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final String label;
    if (today.isBefore(start)) {
      label = l10n.tripStartsIn(start.difference(today).inDays);
    } else if (!today.isAfter(end)) {
      label = l10n.tripUnderway;
    } else {
      return const SizedBox.shrink();
    }
    return Container(
      key: const Key('trip-countdown'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.airplaneTakeoff, size: 16, color: context.colors.brand),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: const Color(0xFF0A0A0A)),
          ),
        ],
      ),
    );
  }
}

class _TripFacts extends StatelessWidget {
  const _TripFacts({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.mutedForeground,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          trip.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 2),
        Text(
          '${trip.destinationName} · ${l10n.tripDaysCount(trip.dayCount)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: muted,
        ),
        Text(_tripDates(trip), style: muted),
        const SizedBox(height: 6),
        TripChip(
          label: displayStatusLabel(l10n, trip.displayStatus),
          color: statusColor(colors, trip.displayStatus),
        ),
      ],
    );
  }
}
