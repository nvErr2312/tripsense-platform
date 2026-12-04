import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/app_tokens.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../data/reservations_repository_impl.dart';
import '../domain/reservations.dart';
import 'reservations_controllers.dart';
import 'widgets/reservation_widgets.dart';

class RentalsScreen extends ConsumerStatefulWidget {
  const RentalsScreen({super.key});

  @override
  ConsumerState<RentalsScreen> createState() => _RentalsScreenState();
}

class _RentalsScreenState extends ConsumerState<RentalsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final async = ref.watch(rentalItemsProvider(_query));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.rentalsTitle,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.page),
            child: TextField(
              key: const Key('rental-search'),
              controller: _search,
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), () {
                  if (mounted) setState(() => _query = v.trim());
                });
              },
              decoration: InputDecoration(
                hintText: l10n.rentalsTitle,
                prefixIcon: const Icon(AppIcons.magnifyingGlass),
              ),
            ),
          ),
          Expanded(
            child: async.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(rentalItemsProvider(_query)),
              ),
              data: (items) => items.isEmpty
                  ? EmptyView(
                      message: l10n.rentalsNone,
                      icon: AppIcons.motorcycle,
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.page,
                        0,
                        AppSpacing.page,
                        AppSpacing.page,
                      ),
                      children: [
                        for (final item in items)
                          ReservationCard(
                            key: Key('rental-item-${item.id}'),
                            onTap: () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              showDragHandle: true,
                              builder: (_) => RentalSheet(item: item),
                            ),
                            child: Row(
                              children: [
                                if (item.thumbnailUrl != null)
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.lg,
                                    ),
                                    child: CachedNetworkImage(
                                      imageUrl: item.thumbnailUrl!,
                                      width: 72,
                                      height: 72,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, _, _) =>
                                          const SizedBox(width: 72, height: 72),
                                    ),
                                  ),
                                if (item.thumbnailUrl != null)
                                  const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      Text(
                                        l10n.rentalsPerDay(
                                          formatVnd(context, item.pricePerDay),
                                        ),
                                      ),
                                      if (item.depositAmount != null)
                                        Text(
                                          l10n.rentalsDeposit(
                                            formatVnd(
                                              context,
                                              item.depositAmount!,
                                            ),
                                          ),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: context
                                                    .colors
                                                    .mutedForeground,
                                              ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class RentalSheet extends ConsumerStatefulWidget {
  const RentalSheet({super.key, required this.item});

  final RentalItem item;

  @override
  ConsumerState<RentalSheet> createState() => _RentalSheetState();
}

class _RentalSheetState extends ConsumerState<RentalSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  late DateTime _pickup = DateTime.now().add(const Duration(days: 1, hours: 1));
  late DateTime _return = DateTime.now().add(const Duration(days: 2, hours: 1));
  int _quantity = 1;
  late bool _delivery = !widget.item.storePickupAvailable;
  final _address = TextEditingController();
  bool _invalid = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context);
    if (_name.text.trim().isEmpty ||
        _phone.text.trim().isEmpty ||
        !_return.isAfter(_pickup) ||
        !_pickup.isAfter(DateTime.now()) ||
        (_delivery && _address.text.trim().isEmpty)) {
      setState(() => _invalid = true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(reservationsRepositoryProvider)
          .bookRental(
            RentalDraft(
              item: widget.item,
              pickupAt: _pickup,
              returnAt: _return,
              quantity: _quantity,
              customerName: _name.text,
              customerPhone: _phone.text,
              note: _note.text,
              deliveryAddress: _delivery ? _address.text : null,
            ),
          );
      ref.invalidate(myRentalsProvider);
      if (!mounted) return;
      Navigator.pop(context);
      showTextSnack(context, l10n.rentalsBooked);
    } on Object catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showFailureSnack(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String stamp(DateTime d) =>
        '${formatDate(context, d)} ${TimeOfDay.fromDateTime(d).format(context)}';
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
        left: AppSpacing.page,
        right: AppSpacing.page,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.item.name,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (widget.item.description != null) Text(widget.item.description!),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(
              key: const Key('rental-pickup'),
              onPressed: () async {
                final picked = await _pickDateTime(_pickup);
                if (picked != null) setState(() => _pickup = picked);
              },
              child: Text('${l10n.rentalsPickup}: ${stamp(_pickup)}'),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton(
              key: const Key('rental-return'),
              onPressed: () async {
                final picked = await _pickDateTime(_return);
                if (picked != null) setState(() => _return = picked);
              },
              child: Text('${l10n.rentalsReturn}: ${stamp(_return)}'),
            ),
            if (widget.item.deliveryAvailable &&
                widget.item.storePickupAvailable)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: SegmentedButton<bool>(
                  key: const Key('rental-mode'),
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(l10n.rentalsStorePickup),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(l10n.rentalsDelivery),
                    ),
                  ],
                  selected: {_delivery},
                  onSelectionChanged: (v) =>
                      setState(() => _delivery = v.first),
                ),
              ),
            if (_delivery) ...[
              TextField(
                key: const Key('rental-address'),
                controller: _address,
                decoration: InputDecoration(
                  labelText: l10n.rentalsAddress,
                  helperText: widget.item.deliveryFee == null
                      ? null
                      : l10n.rentalsDeliveryFee(
                          formatVnd(context, widget.item.deliveryFee!),
                        ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            Row(
              children: [
                Expanded(child: Text(l10n.rentalsQuantity)),
                IconButton(
                  icon: const Icon(AppIcons.minusCircle),
                  onPressed: _quantity > 1
                      ? () => setState(() => _quantity--)
                      : null,
                ),
                Text('$_quantity'),
                IconButton(
                  icon: const Icon(AppIcons.plusCircle),
                  onPressed: () => setState(() => _quantity++),
                ),
              ],
            ),
            TextField(
              key: const Key('rental-name'),
              controller: _name,
              decoration: InputDecoration(labelText: l10n.rentalsName),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              key: const Key('rental-phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: l10n.rentalsPhone),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _note,
              maxLength: 300,
              decoration: InputDecoration(labelText: l10n.rentalsNote),
            ),
            if (_invalid)
              Text(
                l10n.rentalsInvalid,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              key: const Key('rental-send'),
              onPressed: _busy ? null : _send,
              child: Text(l10n.rentalsSend),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }
}
