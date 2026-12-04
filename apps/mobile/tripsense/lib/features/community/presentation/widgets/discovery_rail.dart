import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/design/app_tokens.dart';
import '../../../../app/routes.dart';
import '../../../../core/ui/app_icons.dart';
import '../../../../core/ui/snack.dart';
import '../../../../l10n/gen/app_localizations.dart';
import '../../data/community_repository_impl.dart';
import '../../domain/community.dart';
import '../community_controllers.dart';
import 'post_card.dart';

/// Trending destinations and suggested creators above the feed. Hides itself
/// when both lists are empty or unavailable.
class DiscoveryRail extends ConsumerWidget {
  const DiscoveryRail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final trending = ref.watch(trendingDestinationsProvider).value ?? const [];
    final creators = ref.watch(suggestedCreatorsProvider).value ?? const [];
    final weather = ref.watch(destinationWeatherProvider('danang')).value;
    if (trending.isEmpty && creators.isEmpty && weather == null) {
      return const SizedBox.shrink();
    }

    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (weather != null) ...[
            Container(
              key: const Key('weather-card'),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: context.colors.amberSoft,
                borderRadius: BorderRadius.circular(AppRadius.xl),
              ),
              child: Row(
                children: [
                  Icon(AppIcons.sun, color: context.colors.amber),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      '${weather.cityName} · ${weather.temperature.round()}°C'
                      ' · ${weather.condition}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: context.colors.foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (trending.isNotEmpty) ...[
            title(l10n.communityTrending),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final d in trending)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: Chip(
                        avatar: const Icon(AppIcons.trendUp, size: 16),
                        label: Text(
                          '${d.name} · ${l10n.communityShares(d.shareCount)}',
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (creators.isNotEmpty) ...[
            title(l10n.communityCreators),
            SizedBox(
              height: 112,
              child: ListView.separated(
                clipBehavior: Clip.none,
                scrollDirection: Axis.horizontal,
                itemCount: creators.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: AppSpacing.md),
                itemBuilder: (_, i) => _CreatorTile(creator: creators[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CreatorTile extends ConsumerStatefulWidget {
  const _CreatorTile({required this.creator});

  final SuggestedCreator creator;

  @override
  ConsumerState<_CreatorTile> createState() => _CreatorTileState();
}

class _CreatorTileState extends ConsumerState<_CreatorTile> {
  late bool _following = widget.creator.isFollowing;

  Future<void> _toggle() async {
    final next = !_following;
    setState(() => _following = next);
    try {
      final result = await ref
          .read(communityRepositoryProvider)
          .setFollow(widget.creator.id, follow: next);
      if (mounted) setState(() => _following = result);
    } on Object catch (e) {
      if (mounted) {
        setState(() => _following = !next);
        showFailureSnack(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final c = widget.creator;
    final author = PostAuthor(id: c.id, name: c.name, avatarUrl: c.avatarUrl);
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      onTap: () => context.push(Routes.communityUser(c.id), extra: author),
      child: Container(
        width: 140,
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(AppRadius.card),
          boxShadow: AppShadows.soft,
        ),
        child: Column(
          children: [
            UserAvatar(author: author, radius: 18),
            Text(
              c.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            SizedBox(
              height: 28,
              child: TextButton(
                key: Key('creator-follow-${c.id}'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 28),
                  padding: EdgeInsets.zero,
                ),
                onPressed: _toggle,
                child: Text(
                  _following ? l10n.communityFollowing : l10n.communityFollow,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
