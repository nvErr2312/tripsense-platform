import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/safe_pop.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import 'community_controllers.dart';
import 'widgets/post_card.dart';

/// Trip shares the user bookmarked.
class SavedPostsScreen extends ConsumerStatefulWidget {
  const SavedPostsScreen({super.key});

  @override
  ConsumerState<SavedPostsScreen> createState() => _SavedPostsScreenState();
}

class _SavedPostsScreenState extends ConsumerState<SavedPostsScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 500) {
        ref.read(savedPostsControllerProvider.notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saved = ref.watch(savedPostsControllerProvider);
    final notifier = ref.read(savedPostsControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        leading: linkBack(context),
        title: Text(l10n.communitySaved),
      ),
      body: RefreshIndicator(
        onRefresh: notifier.refresh,
        child: saved.when(
          loading: () => const LoadingView(),
          error: (e, _) => ListView(
            children: [
              ErrorView(
                error: e,
                onRetry: notifier.refresh,
                secondaryLabel: l10n.communityBack,
                onSecondary: () => context.go(Routes.community),
              ),
            ],
          ),
          data: (state) => state.items.isEmpty
              ? ListView(
                  children: [
                    const SizedBox(height: AppSpacing.xxl),
                    EmptyView(
                      message: l10n.communityEmpty,
                      icon: AppIcons.bookmarkSimple,
                    ),
                  ],
                )
              : ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.all(AppSpacing.page),
                  children: [
                    for (final post in state.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                        child: PostCard(
                          post: post,
                          onChanged: notifier.replace,
                          onDeleted: notifier.refresh,
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
