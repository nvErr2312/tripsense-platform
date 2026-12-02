import 'package:flutter/material.dart';

import '../../../app/design/app_tokens.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/ui/failure_message.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../domain/trips.dart';

String displayStatusLabel(AppLocalizations l10n, TripDisplayStatus status) =>
    switch (status) {
      TripDisplayStatus.draft => l10n.tripStatusDraft,
      TripDisplayStatus.upcoming => l10n.tripStatusUpcoming,
      TripDisplayStatus.ongoing => l10n.tripStatusOngoing,
      TripDisplayStatus.completed => l10n.tripStatusCompleted,
      TripDisplayStatus.cancelled => l10n.tripStatusCancelled,
      TripDisplayStatus.archived => l10n.tripStatusArchived,
    };

String roleLabel(AppLocalizations l10n, TripMemberRole role) => switch (role) {
  TripMemberRole.owner => l10n.tripRoleOwner,
  TripMemberRole.editor => l10n.tripRoleEditor,
  TripMemberRole.viewer => l10n.tripRoleViewer,
};

String itemTypeLabel(AppLocalizations l10n, ItineraryItemType type) =>
    switch (type) {
      ItineraryItemType.place => l10n.tripItemTypePlace,
      ItineraryItemType.meal => l10n.tripItemTypeMeal,
      ItineraryItemType.hotel => l10n.tripItemTypeHotel,
      ItineraryItemType.flight => l10n.tripItemTypeFlight,
      ItineraryItemType.transfer => l10n.tripItemTypeTransfer,
      ItineraryItemType.activity => l10n.tripItemTypeActivity,
      ItineraryItemType.note => l10n.tripItemTypeNote,
    };

IconData itemTypeIcon(ItineraryItemType type) => switch (type) {
  ItineraryItemType.place => Icons.place_outlined,
  ItineraryItemType.meal => Icons.restaurant_outlined,
  ItineraryItemType.hotel => Icons.hotel_outlined,
  ItineraryItemType.flight => Icons.flight_outlined,
  ItineraryItemType.transfer => Icons.directions_bus_outlined,
  ItineraryItemType.activity => Icons.local_activity_outlined,
  ItineraryItemType.note => Icons.sticky_note_2_outlined,
};

Color statusColor(AppColors colors, TripDisplayStatus status) =>
    switch (status) {
      TripDisplayStatus.ongoing => colors.emerald,
      TripDisplayStatus.upcoming => colors.blue,
      TripDisplayStatus.cancelled => colors.destructive,
      TripDisplayStatus.completed => colors.mutedForeground,
      TripDisplayStatus.archived => colors.mutedForeground,
      TripDisplayStatus.draft => colors.amber,
    };

/// `2026-12-24` -> `24/12/2026`; falls back to the raw text.
String formatDate(String iso) {
  final date = DateTime.tryParse(iso);
  if (date == null) return iso;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year}';
}

String isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// `07:30:00` -> `07:30`.
String shortTime(String? time) =>
    time == null || time.length < 5 ? (time ?? '') : time.substring(0, 5);

String timeOfDayWire(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}:00';

void showFailureSnack(BuildContext context, Object error) {
  final l10n = AppLocalizations.of(context);
  final failure = error is AppFailure
      ? error
      : const AppFailure(type: AppFailureType.unknown);
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(failureMessage(l10n, failure))));
}

/// Small rounded tag, e.g. the trip status.
class TripChip extends StatelessWidget {
  const TripChip({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: color,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
