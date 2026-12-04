import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/color_tiles.dart';
import '../../../core/ui/sections.dart';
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
    final top = MediaQuery.paddingOf(context).top;
    final canPop = Navigator.canPop(context);
    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            SizedBox(
              height: top + 190,
              child: Stack(
                children: [
                  Positioned.fill(
                    bottom: 48,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(32),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: AppGradients.hero,
                            ),
                          ),
                          if (coverUrl != null)
                            Image.network(
                              coverUrl,
                              key: const Key('profile-cover'),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.center,
                                colors: [Color(0x66000000), Color(0x00000000)],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: top,
                    left: AppSpacing.sm,
                    right: AppSpacing.sm,
                    height: kToolbarHeight,
                    child: Row(
                      children: [
                        if (canPop) const BackButton(color: Colors.white),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            l10n.navProfile,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const Key('profile-settings'),
                          tooltip: l10n.navSettings,
                          color: Colors.white,
                          icon: const Icon(AppIcons.gearSix),
                          onPressed: () => context.push(Routes.settings),
                        ),
                      ],
                    ),
                  ),
                  if (user != null)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: CircleAvatar(
                        radius: 52,
                        backgroundColor: colors.background,
                        child: CircleAvatar(
                          radius: 47,
                          backgroundColor: colors.secondary,
                          foregroundColor: colors.primary,
                          backgroundImage: avatarUrl == null
                              ? null
                              : NetworkImage(avatarUrl),
                          child: avatarUrl == null
                              ? Text(
                                  (name ?? '?').characters.first.toUpperCase(),
                                  style: theme.textTheme.headlineMedium
                                      ?.copyWith(
                                        color: colors.primary,
                                        fontWeight: FontWeight.w900,
                                      ),
                                )
                              : null,
                        ),
                      ),
                    ),
                ],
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
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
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
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                AppIcons.mapPinFill,
                                size: 15,
                                color: colors.primary,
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
                            IconButton.filledTonal(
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
                    const SizedBox(height: AppSpacing.xl),
                    SectionCard(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      children: [
                        ShortcutRow([
                          Shortcut(
                            id: 'trips',
                            icon: AppIcons.suitcaseRollingFill,
                            color: AppTileColors.orange,
                            label: l10n.navTrips,
                            onTap: () => context.go(Routes.trips),
                          ),
                          Shortcut(
                            id: 'reservations',
                            icon: AppIcons.receiptFill,
                            color: AppTileColors.teal,
                            label: l10n.reservationsTitle,
                            onTap: () => context.push(Routes.reservations),
                          ),
                          Shortcut(
                            id: 'community',
                            icon: AppIcons.chatsCircleFill,
                            color: AppTileColors.green,
                            label: l10n.navCommunity,
                            onTap: () => context.push(Routes.community),
                          ),
                          Shortcut(
                            id: 'saved',
                            icon: AppIcons.heartFill,
                            color: AppTileColors.rose,
                            label: l10n.navSaved,
                            onTap: () => context.go(Routes.saved),
                          ),
                        ]),
                      ],
                    ),
                  ],
                  SectionCard(
                    children: [
                      SettingRow(
                        icon: AppIcons.gearSix,
                        color: AppTileColors.brown,
                        title: l10n.navSettings,
                        onTap: () => context.push(Routes.settings),
                      ),
                      SettingRow(
                        icon: AppIcons.headset,
                        color: AppTileColors.teal,
                        title: l10n.settingsSupport,
                        onTap: () => context.push(Routes.support),
                      ),
                      SettingRow(
                        key: const Key('profile-logout'),
                        icon: AppIcons.signOut,
                        color: colors.destructive,
                        title: l10n.commonLogout,
                        titleColor: colors.destructive,
                        trailing: const SizedBox.shrink(),
                        onTap: () => ref
                            .read(sessionControllerProvider.notifier)
                            .logout(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
