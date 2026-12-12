import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/app_buttons.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/page_header.dart';
import '../../../core/ui/safe_pop.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../auth/presentation/session_controller.dart';
import '../../places/data/location_service.dart';
import '../domain/profile.dart';
import 'profile_controller.dart';

/// Own profile: avatar, name, location, bio, edit, and settings in the bar.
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
        // The menu button as a tab; a back arrow when opened any other way.
        // Same row as the other tab headers: 72dp tall, 16dp gutters.
        toolbarHeight: 72,
        leading: Padding(
          padding: const EdgeInsets.only(left: AppSpacing.page),
          child: ShellScope.leadingOf(context) ?? linkBack(context),
        ),
        leadingWidth: 76,
        centerTitle: true,
        title: Text(l10n.navProfile),
        // Everything else about the account lives in the side panel.
        actions: [
          IconButton(
            key: const Key('profile-settings'),
            tooltip: l10n.navSettings,
            icon: const Icon(AppIcons.gearSix),
            onPressed: () => context.push(Routes.settings),
          ),
          const SizedBox(width: AppSpacing.page),
        ],
      ),
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            if (coverUrl != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.hero),
                  child: AspectRatio(
                    aspectRatio: 3,
                    child: Image.network(
                      coverUrl,
                      key: const Key('profile-cover'),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          ColoredBox(color: colors.muted),
                    ),
                  ),
                ),
              ),
            if (user != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.lg),
                child: Center(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: AppTone.of(name ?? '').soft(context),
                    foregroundColor: AppTone.of(name ?? '').strong(context),
                    backgroundImage: avatarUrl == null
                        ? null
                        : NetworkImage(avatarUrl),
                    child: avatarUrl == null
                        ? Text(
                            (name ?? '?').characters.first.toUpperCase(),
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: AppTone.of(name ?? '').strong(context),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.page),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (user != null) ...[
                    Text(
                      name ?? '',
                      key: const Key('profile-name'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.email,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                    if (profile?.location != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.accent,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                AppIcons.mapPinFill,
                                size: 15,
                                color: colors.mutedForeground,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  profile!.location!,
                                  key: const Key('profile-location'),
                                  style: theme.textTheme.labelLarge,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      profile?.bio ?? l10n.profileEmptyBio,
                      key: const Key('profile-bio'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: profile?.bio == null
                            ? colors.mutedForeground
                            : null,
                      ),
                    ),
                    if (profile != null && profile.socialLinks.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: AppSpacing.sm,
                        children: [
                          for (final entry in profile.socialLinks.entries)
                            RoundIconButton(
                              filled: false,
                              key: Key('social-${entry.key}'),
                              tooltip: entry.key.isEmpty
                                  ? entry.key
                                  : entry.key[0].toUpperCase() +
                                        entry.key.substring(1),
                              icon: Icon(
                                entry.key == 'facebook'
                                    ? AppIcons.facebookLogoFill
                                    : (entry.key == 'instagram'
                                          ? AppIcons.camera
                                          : AppIcons.linkSimple),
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
                    const SizedBox(height: AppSpacing.lg),
                    Center(
                      child: FilledButton.icon(
                        key: const Key('profile-edit'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(220, 46),
                        ),
                        icon: const Icon(AppIcons.pencilSimple, size: 18),
                        label: Text(l10n.profileEdit),
                        onPressed: () => context.push(Routes.profileEdit),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
