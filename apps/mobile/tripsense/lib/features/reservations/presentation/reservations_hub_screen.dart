import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/color_tiles.dart';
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
              icon: const Icon(AppIcons.plus),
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
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.tab,
            splashBorderRadius: BorderRadius.circular(AppRadius.pill),
            indicator: BoxDecoration(
              gradient: AppGradients.hero,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            labelColor: Colors.white,
            unselectedLabelColor: context.colors.foreground,
            labelStyle: const TextStyle(fontWeight: FontWeight.w800),
            tabs: [
              _PillTab(AppIcons.buildings, l10n.reservationsTabHotels),
              _PillTab(AppIcons.forkKnife, l10n.reservationsTabRestaurants),
              _PillTab(AppIcons.personSimpleHike, l10n.reservationsTabGuides),
              _PillTab(AppIcons.motorcycle, l10n.reservationsTabRentals),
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
  const _AsyncList({
    required this.provider,
    required this.itemBuilder,
    required this.emptyIcon,
    required this.emptyColor,
    required this.discover,
  });

  final IconData emptyIcon;
  final Color emptyColor;
  final String discover;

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
                padding: const EdgeInsets.all(AppSpacing.page),
                children: [
                  const SizedBox(height: AppSpacing.xxl),
                  Center(child: IconBadge(emptyIcon, emptyColor, size: 112)),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    l10n.reservationsEmpty,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Center(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(200, 46),
                      ),
                      icon: const Icon(AppIcons.magnifyingGlass, size: 18),
                      label: Text(l10n.reservationsDiscover),
                      onPressed: () => context.push(discover),
                    ),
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

class _PillTab extends StatelessWidget {
  const _PillTab(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Tab(
    height: 42,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon, size: 18), const SizedBox(width: 6), Text(label)],
      ),
    ),
  );
}

class _CancelButton extends StatelessWidget {
  const _CancelButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: context.colors.destructive),
      icon: const Icon(AppIcons.x, size: 16),
      label: Text(AppLocalizations.of(context).reservationsCancel),
      onPressed: onPressed,
    ),
  );
}

class _HotelsTab extends StatelessWidget {
  const _HotelsTab();

  @override
  Widget build(BuildContext context) => _AsyncList<HotelBooking>(
    provider: hotelBookingsProvider,
    emptyIcon: AppIcons.buildingsFill,
    emptyColor: AppTileColors.orange,
    discover: Routes.hotels,
    itemBuilder: (context, ref, b) {
      final l10n = AppLocalizations.of(context);
      return BookingCard(
        key: Key('hotel-booking-${b.id}'),
        icon: AppIcons.buildingsFill,
        color: AppTileColors.orange,
        title: b.hotelName,
        subtitle: b.roomName,
        status: b.status,
        onTap: () => context.push(Routes.hotelBooking(b.id)),
        children: [
          DateSpan(
            fromLabel: l10n.bookingFrom,
            from: formatDate(context, b.checkIn),
            toLabel: l10n.bookingTo,
            to: formatDate(context, b.checkOut),
          ),
          const SizedBox(height: AppSpacing.md),
          PriceText(formatVnd(context, b.total)),
          if (b.canCancel)
            _CancelButton(
              key: Key('cancel-hotel-${b.id}'),
              onPressed: () => _run(
                context,
                ref,
                () => ref
                    .read(reservationsRepositoryProvider)
                    .cancelHotelBooking(b),
                () => ref.invalidate(hotelBookingsProvider),
              ),
            ),
        ],
      );
    },
  );
}

class _RestaurantsTab extends StatelessWidget {
  const _RestaurantsTab();

  @override
  Widget build(BuildContext context) => _AsyncList<RestaurantRequest>(
    provider: myRestaurantRequestsProvider,
    emptyIcon: AppIcons.forkKnifeFill,
    emptyColor: AppTileColors.rose,
    discover: Routes.restaurants,
    itemBuilder: (context, ref, r) {
      final l10n = AppLocalizations.of(context);
      return BookingCard(
        key: Key('restaurant-request-${r.id}'),
        icon: AppIcons.forkKnifeFill,
        color: AppTileColors.rose,
        title: r.businessName,
        subtitle: l10n.restaurantParties(r.adults, r.children),
        status: r.state,
        children: [
          InfoLine(
            AppIcons.calendarDots,
            '${formatDate(context, r.startAt.toLocal())} · '
            '${TimeOfDay.fromDateTime(r.startAt.toLocal()).format(context)}',
          ),
          if (r.decisionReason != null)
            InfoLine(AppIcons.chatCircleText, r.decisionReason!),
          if (r.canCancel)
            _CancelButton(
              key: Key('cancel-restaurant-${r.id}'),
              onPressed: () => _run(
                context,
                ref,
                () => ref
                    .read(reservationsRepositoryProvider)
                    .cancelRestaurantRequest(r),
                () => ref.invalidate(myRestaurantRequestsProvider),
              ),
            ),
        ],
      );
    },
  );
}

class _GuidesTab extends StatelessWidget {
  const _GuidesTab();

  @override
  Widget build(BuildContext context) => _AsyncList<GuideInquiry>(
    provider: myInquiriesProvider,
    emptyIcon: AppIcons.personSimpleHike,
    emptyColor: AppTileColors.green,
    discover: Routes.guides,
    itemBuilder: (context, ref, i) => BookingCard(
      key: Key('inquiry-${i.id}'),
      icon: AppIcons.personSimpleHike,
      color: AppTileColors.green,
      title: i.goals ?? AppLocalizations.of(context).inquiryDetailTitle,
      status: i.state,
      onTap: () => context.push(Routes.guideInquiry(i.id)),
      children: [
        InfoLine(AppIcons.calendarDots, formatDate(context, i.createdAt)),
      ],
    ),
  );
}

class _RentalsTab extends StatelessWidget {
  const _RentalsTab();

  @override
  Widget build(BuildContext context) => _AsyncList<RentalBooking>(
    provider: myRentalsProvider,
    emptyIcon: AppIcons.motorcycle,
    emptyColor: AppTileColors.teal,
    discover: Routes.rentals,
    itemBuilder: (context, ref, r) {
      final l10n = AppLocalizations.of(context);
      return BookingCard(
        key: Key('rental-${r.id}'),
        icon: AppIcons.motorcycle,
        color: AppTileColors.teal,
        title: '${r.itemName} × ${r.quantity}',
        subtitle: r.code,
        status: r.status,
        children: [
          DateSpan(
            fromLabel: l10n.bookingFrom,
            from: formatDate(context, r.pickupAt),
            toLabel: l10n.bookingTo,
            to: formatDate(context, r.returnAt),
          ),
          const SizedBox(height: AppSpacing.md),
          PriceText(formatVnd(context, r.total)),
          if (r.canCancel)
            _CancelButton(
              key: Key('cancel-rental-${r.id}'),
              onPressed: () => _run(
                context,
                ref,
                () =>
                    ref.read(reservationsRepositoryProvider).cancelRental(r.id),
                () => ref.invalidate(myRentalsProvider),
              ),
            ),
        ],
      );
    },
  );
}
