import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/app_tokens.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/safe_pop.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../domain/trips.dart';
import 'create_trip_screen.dart';
import 'trips_controller.dart';

/// Budget breakdown derived from the trip: total, per day and per person.
class TripBudgetScreen extends ConsumerWidget {
  const TripBudgetScreen({super.key, required this.tripId, this.initial});

  final String tripId;
  final Trip? initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final async = ref.watch(tripProvider(tripId));
    final trip = async.value ?? initial;

    return Scaffold(
      appBar: AppBar(leading: linkBack(context), title: Text(l10n.budgetTitle)),
      body: trip == null
          ? (async.hasError
                ? ErrorView(
                    error: async.error!,
                    onRetry: () => ref.invalidate(tripProvider(tripId)),
                  )
                : const LoadingView())
          : _Breakdown(trip: trip),
    );
  }
}

class _Breakdown extends ConsumerWidget {
  const _Breakdown({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final budget = trip.budgetAmount;

    if (budget == null || budget <= 0) {
      return EmptyView(icon: AppIcons.wallet, message: l10n.budgetNotSet);
    }
    final days = trip.dayCount < 1 ? 1 : trip.dayCount;
    final travelers = trip.travelerCount;

    Widget tile(String label, num amount, {bool big = false}) => Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            formatVnd(context, amount),
            style: big
                ? theme.textTheme.headlineMedium
                : theme.textTheme.titleLarge,
          ),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.page),
      children: [
        tile(l10n.budgetTotal, budget, big: true),
        tile(l10n.budgetPerDay, budget / days),
        if (travelers != null && travelers > 0)
          tile(l10n.budgetPerPerson, budget / travelers),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Text(
            l10n.budgetNote,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.mutedForeground,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
          key: const Key('budget-edit'),
          onPressed: () async {
            final changed = await Navigator.of(context).push<bool>(
              MaterialPageRoute(builder: (_) => CreateTripScreen(trip: trip)),
            );
            if (changed == true) ref.invalidate(tripProvider(trip.id));
          },
          child: Text(l10n.budgetChange),
        ),
      ],
    );
  }
}
