import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/design/app_tokens.dart';
import '../../../../app/routes.dart';
import '../../../../core/ui/app_chip.dart';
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
      child: Text(text, style: theme.textTheme.titleSmall),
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
                color: context.colors.muted,
                borderRadius: BorderRadius.circular(AppRadius.xl),
              ),
              child: Row(
                children: [
                  Icon(
                    _weatherIcon(weather.condition),
                    color: context.colors.foreground,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      '${weather.cityName}, ${weather.temperature.round()}°C'
                      ', ${weather.condition}',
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
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final d in trending)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: AppChip(
                        avatar: const Icon(AppIcons.mapPin, size: 16),
                        label: Text(d.name),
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
              // Grows with the system text size so the follow pill is never
              // clipped.
              height:
                  140 +
                  40 *
                      (MediaQuery.textScalerOf(
                            context,
                          ).scale(1).clamp(1.0, 1.6) -
                          1),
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
          border: Border.all(color: context.colors.border),
        ),
        child: Column(
          children: [
            UserAvatar(author: author, radius: 22),
            const SizedBox(height: 4),
            Text(
              c.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpacing.sm),
            // Black pill to follow, grey once following.
            InkWell(
              key: Key('creator-follow-${c.id}'),
              customBorder: const StadiumBorder(),
              onTap: _toggle,
              // 44dp hit area around a 36dp pill.
              child: SizedBox(
                height: 44,
                width: double.infinity,
                child: Center(
                  child: Container(
                    height: 36,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: ShapeDecoration(
                      color: _following ? colors.muted : colors.primary,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      _following
                          ? l10n.communityFollowing
                          : l10n.communityFollow,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: _following
                            ? colors.foreground
                            : colors.primaryForeground,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The icon for what the sky is doing; the service words it in Vietnamese or
/// English.
IconData _weatherIcon(String condition) {
  final sky = condition.toLowerCase();
  bool has(List<String> words) => words.any(sky.contains);
  if (has(['giông', 'dông', 'sấm', 'thunder', 'storm'])) {
    return AppIcons.cloudLightning;
  }
  if (has(['mưa', 'rain', 'drizzle', 'shower'])) return AppIcons.cloudRain;
  if (has(['sương', 'fog', 'mist', 'haze'])) return AppIcons.cloudFog;
  if (has(['quang', 'nắng', 'clear', 'sunny'])) return AppIcons.sun;
  if (has(['ít mây', 'partly', 'few clouds'])) return AppIcons.cloudSun;
  if (has(['mây', 'cloud', 'overcast', 'u ám'])) return AppIcons.cloud;
  return AppIcons.cloudSun;
}
