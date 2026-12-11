import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/app_tokens.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/safe_pop.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../data/community_repository_impl.dart';
import '../domain/community.dart';
import 'community_controllers.dart';
import 'widgets/post_card.dart';

/// A traveler's posts with a follow button.
class CommunityUserScreen extends ConsumerStatefulWidget {
  const CommunityUserScreen({super.key, required this.userId, this.author});

  final String userId;
  final PostAuthor? author;

  @override
  ConsumerState<CommunityUserScreen> createState() =>
      _CommunityUserScreenState();
}

class _CommunityUserScreenState extends ConsumerState<CommunityUserScreen> {
  final _scroll = ScrollController();
  bool? _following;

  FeedKey get _key => (filter: FeedFilter.all, userId: widget.userId);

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

  Future<void> _toggleFollow(bool current) async {
    setState(() => _following = !current);
    try {
      final result = await ref
          .read(communityRepositoryProvider)
          .setFollow(widget.userId, follow: !current);
      if (mounted) setState(() => _following = result);
    } on Object catch (e) {
      if (mounted) {
        setState(() => _following = current);
        showFailureSnack(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final feed = ref.watch(feedControllerProvider(_key));
    final notifier = ref.read(feedControllerProvider(_key).notifier);
    final firstPost = feed.value?.items.firstOrNull;
    final author = firstPost?.author ?? widget.author;
    final following = _following ?? author?.isFollowing ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: linkBack(context),
        title: Text(author?.name ?? l10n.userPostsTitle),
      ),
      body: RefreshIndicator(
        onRefresh: notifier.refresh,
        child: feed.when(
          loading: () => const LoadingView(),
          error: (e, _) => ListView(
            children: [ErrorView(error: e, onRetry: notifier.refresh)],
          ),
          data: (state) => ListView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.page),
            children: [
              if (author != null)
                Row(
                  children: [
                    UserAvatar(author: author, radius: 28),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        author.name,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    FilledButton(
                      key: const Key('user-follow'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                      ),
                      onPressed: () => _toggleFollow(following),
                      child: Text(
                        following
                            ? l10n.communityFollowing
                            : l10n.communityFollow,
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: AppSpacing.lg),
              if (state.items.isEmpty)
                EmptyView(
                  message: l10n.userPostsEmpty,
                  icon: AppIcons.chatsCircle,
                ),
              for (final post in state.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  child: PostCard(
                    post: post,
                    onChanged: notifier.replace,
                    onDeleted: () => notifier.remove(post.id),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
