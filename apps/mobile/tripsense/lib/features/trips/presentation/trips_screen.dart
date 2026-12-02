import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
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
    final theme = Theme.of(context);
    final trips = ref.watch(tripsControllerProvider);
    final notifier = ref.read(tripsControllerProvider.notifier);

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.tripsTitle,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontSize: 26,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            IconButton(
              key: const Key('open-calendar'),
              tooltip: l10n.calendarOpenCalendar,
              onPressed: () => context.push(Routes.calendar),
              icon: const Icon(Icons.calendar_month_outlined),
            ),
            IconButton.filled(
              key: const Key('create-trip'),
              tooltip: l10n.tripCreate,
              style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => context.push(Routes.tripNew),
              icon: const Icon(Icons.add_rounded, size: 26),
            ),
          ],
        ),
        Text(
          l10n.tripsDescription,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: context.colors.mutedForeground,
          ),
        ),
        const _InvitationsBanner(),
        const SizedBox(height: AppSpacing.lg),
      ],
    );

    return trips.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(error: e, onRetry: notifier.refresh),
      data: (page) {
        if (page.items.isEmpty) {
          return RefreshIndicator(
            onRefresh: notifier.refresh,
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.page),
              children: [
                header,
                const SizedBox(height: AppSpacing.xxl),
                EmptyView(
                  icon: Icons.luggage_outlined,
                  message: '${l10n.tripsEmptyTitle}\n${l10n.tripsEmptyHint}',
                ),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: notifier.refresh,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 600) notifier.loadMore();
              return false;
            },
            child: ListView.separated(
              key: const Key('trips-list'),
              padding: const EdgeInsets.all(AppSpacing.page),
              itemCount: page.items.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.lg),
              itemBuilder: (context, i) {
                if (i == 0) return header;
                final trip = page.items[i - 1];
                return TripCard(
                  trip: trip,
                  onTap: () => context.push(Routes.trip(trip.id), extra: trip),
                );
              },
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
          borderRadius: BorderRadius.circular(AppRadius.xl),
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

class TripCard extends StatelessWidget {
  const TripCard({super.key, required this.trip, required this.onTap});

  final Trip trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadows.soft,
      ),
      child: Material(
        color: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        trip.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    TripChip(
                      label: displayStatusLabel(l10n, trip.displayStatus),
                      color: statusColor(colors, trip.displayStatus),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Icon(
                      Icons.place_outlined,
                      size: 16,
                      color: colors.mutedForeground,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        trip.destinationName,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.mutedForeground,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 16,
                      color: colors.mutedForeground,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${formatDate(trip.startDate)} – ${formatDate(trip.endDate)}'
                      ' · ${l10n.tripDaysCount(trip.dayCount)}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
