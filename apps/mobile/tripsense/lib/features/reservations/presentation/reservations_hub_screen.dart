import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../data/reservations_repository_impl.dart';
import '../domain/reservations.dart';
import 'reservations_controllers.dart';
import 'widgets/reservation_widgets.dart';

/// Everything the traveler booked or requested, grouped by service type.
class ReservationsHubScreen extends ConsumerWidget {
  const ReservationsHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            l10n.reservationsTitle,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          actions: [
            PopupMenuButton<String>(
              key: const Key('hub-discover'),
              icon: const Icon(Icons.add),
              tooltip: l10n.reservationsDiscover,
              onSelected: (path) => context.push(path),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: Routes.hotels,
                  child: Text(l10n.reservationsTabHotels),
                ),
                PopupMenuItem(
                  value: Routes.restaurants,
                  child: Text(l10n.reservationsTabRestaurants),
                ),
                PopupMenuItem(
                  value: Routes.guides,
                  child: Text(l10n.reservationsTabGuides),
                ),
                PopupMenuItem(
                  value: Routes.rentals,
                  child: Text(l10n.reservationsTabRentals),
                ),
              ],
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: l10n.reservationsTabHotels),
              Tab(text: l10n.reservationsTabRestaurants),
              Tab(text: l10n.reservationsTabGuides),
              Tab(text: l10n.reservationsTabRentals),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _HotelsTab(),
            _RestaurantsTab(),
            _GuidesTab(),
            _RentalsTab(),
          ],
        ),
      ),
    );
  }
}

/// Shared list scaffold: pull to refresh, loading / error / empty states.
class _AsyncList<T> extends ConsumerWidget {
  const _AsyncList({required this.provider, required this.itemBuilder});

  final FutureProvider<List<T>> provider;
  final Widget Function(BuildContext, WidgetRef, T) itemBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final async = ref.watch(provider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(provider);
        await ref.read(provider.future).catchError((_) => <T>[]);
      },
      child: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ListView(
          children: [
            ErrorView(error: e, onRetry: () => ref.invalidate(provider)),
          ],
        ),
        data: (items) => items.isEmpty
            ? ListView(
                children: [
                  const SizedBox(height: AppSpacing.xxl),
                  EmptyView(
                    message: l10n.reservationsEmpty,
                    icon: Icons.receipt_long_outlined,
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.all(AppSpacing.page),
                children: [
                  for (final item in items) itemBuilder(context, ref, item),
                ],
              ),
      ),
    );
  }
}

Future<void> _run(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function() action,
  VoidCallback refresh,
) async {
  final l10n = AppLocalizations.of(context);
  final ok = await confirmDialog(
    context,
    title: l10n.reservationsCancelTitle,
    confirmLabel: l10n.reservationsCancel,
  );
  if (!ok) return;
  try {
    await action();
    refresh();
    if (context.mounted) showTextSnack(context, l10n.reservationsCancelled);
  } on Object catch (e) {
    if (context.mounted) showFailureSnack(context, e);
  }
}

class _HotelsTab extends StatelessWidget {
  const _HotelsTab();

  @override
  Widget build(BuildContext context) => _AsyncList<HotelBooking>(
    provider: hotelBookingsProvider,
    itemBuilder: (context, ref, b) {
      final l10n = AppLocalizations.of(context);
      return ReservationCard(
        key: Key('hotel-booking-${b.id}'),
        onTap: () => context.push(Routes.hotelBooking(b.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    b.hotelName,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                StatusPill(b.status),
              ],
            ),
            Text(b.roomName),
            Text(formatDateRange(context, b.checkIn, b.checkOut)),
            Text(
              formatVnd(context, b.total),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (b.canCancel)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: Key('cancel-hotel-${b.id}'),
                  onPressed: () => _run(
                    context,
                    ref,
                    () => ref
                        .read(reservationsRepositoryProvider)
                        .cancelHotelBooking(b),
                    () => ref.invalidate(hotelBookingsProvider),
                  ),
                  child: Text(l10n.reservationsCancel),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _RestaurantsTab extends StatelessWidget {
  const _RestaurantsTab();

  @override
  Widget build(BuildContext context) => _AsyncList<RestaurantRequest>(
    provider: myRestaurantRequestsProvider,
    itemBuilder: (context, ref, r) {
      final l10n = AppLocalizations.of(context);
      return ReservationCard(
        key: Key('restaurant-request-${r.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.businessName,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                StatusPill(r.state),
              ],
            ),
            Text(
              '${formatDate(context, r.startAt.toLocal())} · '
              '${TimeOfDay.fromDateTime(r.startAt.toLocal()).format(context)}',
            ),
            Text(l10n.restaurantParties(r.adults, r.children)),
            if (r.decisionReason != null) Text(r.decisionReason!),
            if (r.canCancel)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: Key('cancel-restaurant-${r.id}'),
                  onPressed: () => _run(
                    context,
                    ref,
                    () => ref
                        .read(reservationsRepositoryProvider)
                        .cancelRestaurantRequest(r),
                    () => ref.invalidate(myRestaurantRequestsProvider),
                  ),
                  child: Text(l10n.reservationsCancel),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _GuidesTab extends StatelessWidget {
  const _GuidesTab();

  @override
  Widget build(BuildContext context) => _AsyncList<GuideInquiry>(
    provider: myInquiriesProvider,
    itemBuilder: (context, ref, i) => ReservationCard(
      key: Key('inquiry-${i.id}'),
      onTap: () => context.push(Routes.guideInquiry(i.id)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i.goals ?? AppLocalizations.of(context).inquiryDetailTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(formatDate(context, i.createdAt)),
              ],
            ),
          ),
          StatusPill(i.state),
        ],
      ),
    ),
  );
}

class _RentalsTab extends StatelessWidget {
  const _RentalsTab();

  @override
  Widget build(BuildContext context) => _AsyncList<RentalBooking>(
    provider: myRentalsProvider,
    itemBuilder: (context, ref, r) {
      final l10n = AppLocalizations.of(context);
      return ReservationCard(
        key: Key('rental-${r.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${r.itemName} × ${r.quantity}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                StatusPill(r.status),
              ],
            ),
            Text(r.code),
            Text(formatDateRange(context, r.pickupAt, r.returnAt)),
            Text(
              formatVnd(context, r.total),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (r.canCancel)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: Key('cancel-rental-${r.id}'),
                  onPressed: () => _run(
                    context,
                    ref,
                    () => ref
                        .read(reservationsRepositoryProvider)
                        .cancelRental(r.id),
                    () => ref.invalidate(myRentalsProvider),
                  ),
                  child: Text(l10n.reservationsCancel),
                ),
              ),
          ],
        ),
      );
    },
  );
}
