import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../domain/community.dart';
import 'community_controllers.dart';
import 'widgets/discovery_rail.dart';
import 'widgets/post_card.dart';

/// Community feed (opened from the avatar menu).
class CommunityScreen extends ConsumerStatefulWidget {
  const CommunityScreen({super.key});

  @override
  ConsumerState<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends ConsumerState<CommunityScreen> {
  final _scroll = ScrollController();
  FeedFilter _filter = FeedFilter.all;

  FeedKey get _key => (filter: _filter, userId: null);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 500) {
        ref.read(feedControllerProvider(_key).notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String _label(AppLocalizations l10n, FeedFilter f) => switch (f) {
    FeedFilter.all => l10n.communityFilterAll,
    FeedFilter.standard => l10n.communityFilterPosts,
    FeedFilter.tripShare => l10n.communityFilterTrips,
  };

  Future<void> _refresh() async {
    ref.invalidate(suggestedCreatorsProvider);
    ref.invalidate(trendingDestinationsProvider);
    await ref.read(feedControllerProvider(_key).notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final feed = ref.watch(feedControllerProvider(_key));
    final notifier = ref.read(feedControllerProvider(_key).notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.communityTitle,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        actions: [
          IconButton(
            key: const Key('community-saved'),
            tooltip: l10n.communitySaved,
            icon: const Icon(AppIcons.bookmarkSimple),
            onPressed: () => context.push(Routes.communitySaved),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('community-compose'),
        onPressed: () async {
          final created = await context.push<bool>(Routes.communityCompose);
          if (created == true) unawaited(notifier.refresh());
        },
        icon: const Icon(AppIcons.pencilSimple),
        label: Text(l10n.communityNewPost),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: feed.when(
          loading: () => const LoadingView(),
          error: (e, _) => ListView(
            children: [ErrorView(error: e, onRetry: notifier.refresh)],
          ),
          data: (state) => ListView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              96,
            ),
            children: [
              Text(
                l10n.communitySubtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.colors.mutedForeground,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final f in FeedFilter.values)
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: ChoiceChip(
                          key: Key('feed-filter-${f.name}'),
                          showCheckmark: false,
                          label: Text(_label(l10n, f)),
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: _filter == f
                                ? context.colors.primaryForeground
                                : context.colors.foreground,
                          ),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const DiscoveryRail(),
              if (state.items.isEmpty)
                EmptyView(
                  message: l10n.communityEmpty,
                  icon: AppIcons.chatsCircle,
                ),
              for (final post in state.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  child: PostCard(
                    post: post,
                    onChanged: notifier.replace,
                    onDeleted: () {
                      notifier.remove(post.id);
                      showTextSnack(context, l10n.tripDetailDeleted);
                    },
                  ),
                ),
              if (state.hasMore)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
