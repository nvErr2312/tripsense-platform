import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../auth/presentation/session_controller.dart';
import '../../places/data/location_service.dart';
import '../domain/profile.dart';
import 'profile_controller.dart';

/// Own profile: avatar, name, location, bio, plus edit / settings / log out.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final session = ref.watch(sessionControllerProvider);
    final user = session is SessionAuthenticated ? session.user : null;
    final UserProfile? profile = ref.watch(profileProvider).value;

    final name = profile?.displayName ?? user?.displayName;
    final avatarUrl = profile?.avatarUrl ?? user?.avatarUrl;

    final coverUrl = profile?.coverUrl;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navProfile),
        actions: [
          IconButton(
            key: const Key('profile-settings'),
            tooltip: l10n.navSettings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(Routes.settings),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.page),
        children: [
          if (user != null) ...[
            if (coverUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.card),
                child: AspectRatio(
                  aspectRatio: 16 / 7,
                  child: Image.network(
                    coverUrl,
                    key: const Key('profile-cover'),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            Center(
              child: CircleAvatar(
                radius: 44,
                backgroundColor: colors.secondary,
                backgroundImage: avatarUrl == null
                    ? null
                    : NetworkImage(avatarUrl),
                child: avatarUrl == null
                    ? Text(
                        (name ?? '?').characters.first.toUpperCase(),
                        style: theme.textTheme.headlineSmall,
                      )
                    : null,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              name ?? '',
              key: const Key('profile-name'),
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              user.email,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.mutedForeground,
              ),
            ),
            if (profile?.location != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.place_outlined,
                    size: 16,
                    color: colors.mutedForeground,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    profile!.location!,
                    key: const Key('profile-location'),
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text(
              profile?.bio ?? l10n.profileEmptyBio,
              key: const Key('profile-bio'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: profile?.bio == null ? colors.mutedForeground : null,
              ),
            ),
            if (profile != null && profile.socialLinks.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.sm,
                children: [
                  for (final entry in profile.socialLinks.entries)
                    ActionChip(
                      key: Key('social-${entry.key}'),
                      avatar: Icon(
                        entry.key == 'facebook'
                            ? Icons.facebook
                            : (entry.key == 'instagram'
                                  ? Icons.camera_alt_outlined
                                  : Icons.link),
                        size: 18,
                      ),
                      label: Text(
                        entry.key.isEmpty
                            ? entry.key
                            : entry.key[0].toUpperCase() +
                                  entry.key.substring(1),
                      ),
                      onPressed: () async {
                        final uri = Uri.tryParse(entry.value);
                        if (uri == null) return;
                        try {
                          await ref.read(uriLauncherProvider)(uri);
                        } on Object {
                          // Nothing can open the link: stay silent.
                        }
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            FilledButton.icon(
              key: const Key('profile-edit'),
              icon: const Icon(Icons.edit_outlined),
              label: Text(l10n.profileEdit),
              onPressed: () => context.push(Routes.profileEdit),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          OutlinedButton.icon(
            key: const Key('profile-logout'),
            icon: const Icon(Icons.logout),
            label: Text(l10n.commonLogout),
            onPressed: () =>
                ref.read(sessionControllerProvider.notifier).logout(),
          ),
        ],
      ),
    );
  }
}
