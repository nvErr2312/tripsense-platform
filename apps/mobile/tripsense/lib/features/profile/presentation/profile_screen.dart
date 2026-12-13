import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/app_buttons.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/safe_pop.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../auth/presentation/session_controller.dart';
import '../../collections/presentation/collections_controller.dart';
import '../../community/domain/community.dart';
import '../../community/presentation/community_controllers.dart';
import '../../community/presentation/widgets/post_card.dart';
import '../../places/data/location_service.dart';
import '../../trips/presentation/trips_controller.dart';
import '../domain/profile.dart';
import 'profile_controller.dart';
import 'travel_preferences.dart';

/// Own profile: who you are, what you have here (trips, posts, saved), your
/// travel preferences and your posts.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _postsKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final session = ref.watch(sessionControllerProvider);
    final user = session is SessionAuthenticated ? session.user : null;
    final UserProfile? profile = ref.watch(profileProvider).value;

    final name = profile?.displayName ?? user?.displayName ?? '';
    final avatarUrl = profile?.avatarUrl ?? user?.avatarUrl;
    final coverUrl = profile?.coverUrl;

    final key = (filter: FeedFilter.all, userId: user?.id);
    final posts = user == null ? null : ref.watch(feedControllerProvider(key));
    final trips = ref.watch(tripsControllerProvider).value;
    final saved = ref.watch(savedPlacesProvider(null)).value;

    return Scaffold(
      appBar: AppBar(leading: linkBack(context), title: Text(l10n.navProfile)),
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (user != null &&
              n.metrics.axis == Axis.vertical &&
              n.metrics.extentAfter < 500) {
            ref.read(feedControllerProvider(key).notifier).loadMore();
          }
          return false;
        },
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.page),
          children: [
            if (coverUrl != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.hero),
                child: AspectRatio(
                  aspectRatio: 3,
                  child: Image.network(
                    coverUrl,
                    key: const Key('profile-cover'),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => ColoredBox(color: colors.muted),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            if (user != null) ...[
              Row(
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: colors.muted,
                    foregroundColor: colors.foreground,
                    backgroundImage: avatarUrl == null
                        ? null
                        : NetworkImage(avatarUrl),
                    child: avatarUrl == null
                        ? Text(
                            name.isEmpty
                                ? '?'
                                : name.characters.first.toUpperCase(),
                            style: theme.textTheme.headlineMedium,
                          )
                        : null,
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          key: const Key('profile-name'),
                          style: theme.textTheme.headlineSmall,
                        ),
                        Text(
                          user.email,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.mutedForeground,
                          ),
                        ),
                        if (profile?.location != null)
                          Row(
                            children: [
                              Icon(
                                AppIcons.mapPin,
                                size: 14,
                                color: colors.mutedForeground,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  profile!.location!,
                                  key: const Key('profile-location'),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                profile?.bio ?? l10n.profileEmptyBio,
                key: const Key('profile-bio'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: profile?.bio == null ? colors.mutedForeground : null,
                ),
              ),
              if (profile != null && profile.socialLinks.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Wrap(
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
                                    ? AppIcons.instagramLogo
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
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                key: const Key('profile-edit'),
                icon: const Icon(AppIcons.pencilSimple, size: 18),
                label: Text(l10n.profileEdit),
                onPressed: () => context.push(Routes.profileEdit),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppCard(
                child: Row(
                  children: [
                    _Stat(
                      id: 'trips',
                      count: trips?.total ?? trips?.items.length,
                      label: l10n.profileStatTrips,
                      onTap: () => context.go(Routes.trips),
                    ),
                    _Stat(
                      id: 'posts',
                      count: posts?.value?.total ?? posts?.value?.items.length,
                      label: l10n.profileStatPosts,
                      onTap: () {
                        final target = _postsKey.currentContext;
                        if (target != null) Scrollable.ensureVisible(target);
                      },
                    ),
                    _Stat(
                      id: 'saved',
                      count: saved?.total ?? saved?.items.length,
                      label: l10n.profileStatSaved,
                      onTap: () => context.go(Routes.saved),
                    ),
                  ],
                ),
              ),
              const TravelPreferencesCard(),
              const SizedBox(height: AppSpacing.xl),
              Text(
                l10n.profileMyPosts,
                key: _postsKey,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              ...?posts?.when(
                loading: () => [const LoadingView()],
                error: (e, _) => [
                  ErrorView(
                    error: e,
                    onRetry: () => ref
                        .read(feedControllerProvider(key).notifier)
                        .refresh(),
                  ),
                ],
                data: (state) => [
                  if (state.items.isEmpty)
                    Column(
                      children: [
                        Text(
                          l10n.profileNoPosts,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.mutedForeground,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        OutlinedButton(
                          key: const Key('profile-new-post'),
                          onPressed: () =>
                              context.push(Routes.communityCompose),
                          child: Text(l10n.communityNewPost),
                        ),
                      ],
                    ),
                  for (final post in state.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                      child: PostCard(
                        post: post,
                        onChanged: ref
                            .read(feedControllerProvider(key).notifier)
                            .replace,
                        onDeleted: () => ref
                            .read(feedControllerProvider(key).notifier)
                            .remove(post.id),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One real number about the traveler; tapping goes to it.
class _Stat extends StatelessWidget {
  const _Stat({
    required this.id,
    required this.count,
    required this.label,
    required this.onTap,
  });

  final String id;

  /// Null while loading or when it could not be read.
  final int? count;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: InkWell(
        key: Key('profile-stat-$id'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Column(
            children: [
              Text('${count ?? '–'}', style: theme.textTheme.titleLarge),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.colors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
