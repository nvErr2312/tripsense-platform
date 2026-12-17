import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/app_tokens.dart';
import '../../../core/network/gateway_client.dart';
import '../../../core/ui/app_tiles.dart';
import '../../../core/ui/safe_pop.dart';
import '../../../core/ui/sections.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';

/// Which notification groups may show a banner or send a push.
typedef NotificationPreferences = Map<String, bool>;

const notificationGroups = ['messages', 'community', 'trips', 'bookings'];

class NotificationPreferencesController
    extends AsyncNotifier<NotificationPreferences> {
  static const _path = '/api/social/notifications/preferences';

  NotificationPreferences _parse(Object? data) => {
    for (final group in notificationGroups)
      group: data is Map && data[group] is bool ? data[group] as bool : true,
  };

  @override
  Future<NotificationPreferences> build() => guardApi(() async {
    final response = await ref
        .read(gatewayClientProvider)
        .get<Map<String, dynamic>>(_path);
    return _parse(response.data?['data']);
  });

  /// Applies the switch at once and rolls it back when the save fails.
  Future<bool> set(String group, bool value) async {
    final before = state.value;
    if (before == null) return false;
    final next = {...before, group: value};
    state = AsyncData(next);
    try {
      await ref.read(gatewayClientProvider).put<Object?>(_path, data: next);
      return true;
    } on Object {
      state = AsyncData({...?state.value, group: before[group]!});
      return false;
    }
  }
}

final notificationPreferencesProvider =
    AsyncNotifierProvider.autoDispose<
      NotificationPreferencesController,
      NotificationPreferences
    >(NotificationPreferencesController.new);

class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(notificationPreferencesProvider);

    final rows = [
      ('messages', l10n.notifSettingsMessages, l10n.notifSettingsMessagesHint),
      ('community', l10n.notifSettingsCommunity, l10n.notifSettingsCommunityHint),
      ('trips', l10n.notifSettingsTrips, l10n.notifSettingsTripsHint),
      ('bookings', l10n.notifSettingsBookings, l10n.notifSettingsBookingsHint),
    ];

    Future<void> change(String group, bool value) async {
      final messenger = ScaffoldMessenger.of(context);
      final saved = await ref
          .read(notificationPreferencesProvider.notifier)
          .set(group, value);
      if (!saved) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.notifSettingsSaveFailed)),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(
        leading: linkBack(context),
        title: Text(l10n.notifSettingsTitle),
      ),
      body: state.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(notificationPreferencesProvider),
        ),
        data: (values) => ListView(
          padding: const EdgeInsets.all(AppSpacing.page),
          children: [
            Text(
              l10n.notifSettingsIntro,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.colors.mutedForeground,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SectionCard(
              children: [
                for (final (group, title, hint) in rows)
                  MergeSemantics(
                    child: AppSwitchTile(
                      key: Key('notif-pref-$group'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.xs,
                      ),
                      value: values[group] ?? true,
                      onChanged: (value) => change(group, value),
                      title: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            hint,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: context.colors.mutedForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
