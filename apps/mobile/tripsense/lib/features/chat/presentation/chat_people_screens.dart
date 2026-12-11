import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/app_tiles.dart';
import '../../../core/ui/safe_pop.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../collections/presentation/collections_controller.dart';
import 'chat_controller.dart';
import 'chat_widgets.dart';

/// Search people and start (or reopen) a conversation.
class NewChatScreen extends ConsumerStatefulWidget {
  const NewChatScreen({super.key});

  @override
  ConsumerState<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends ConsumerState<NewChatScreen> {
  final _query = TextEditingController();
  String _value = '';
  bool _opening = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _open(String userId) async {
    final l10n = AppLocalizations.of(context);
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _opening = true);
    try {
      final id = await ref.read(chatActionsProvider).open(userId);
      if (!mounted) return;
      unawaited(router.pushReplacement(Routes.chatThread(id)));
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.chatOpenFailed)));
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final results = ref.watch(chatUserSearchProvider(_value));
    final ownId = ref.watch(signedInUserIdProvider);

    return Scaffold(
      appBar: AppBar(leading: linkBack(context), title: Text(l10n.chatNew)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.page),
            child: TextField(
              key: const Key('chat-search'),
              controller: _query,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: l10n.chatSearchHint,
                prefixIcon: const Icon(AppIcons.magnifyingGlass),
              ),
              onChanged: (v) => setState(() => _value = v),
            ),
          ),
          Expanded(
            child: _value.trim().length < 2
                ? Center(
                    child: Text(
                      l10n.chatSearchMin,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                  )
                : results.when(
                    loading: () => const LoadingView(),
                    error: (e, _) => e is StateError
                        ? const SizedBox.shrink()
                        : ErrorView(
                            error: e,
                            onRetry: () =>
                                ref.invalidate(chatUserSearchProvider(_value)),
                          ),
                    data: (people) {
                      final list = [
                        for (final p in people)
                          if (p.userId != ownId) p,
                      ];
                      if (list.isEmpty) {
                        return EmptyView(
                          icon: AppIcons.userFocus,
                          message: l10n.chatNoResults,
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.page,
                        ),
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final p = list[i];
                          return AppListTile(
                            key: Key('person-${p.userId}'),
                            enabled: !_opening,
                            contentPadding: EdgeInsets.zero,
                            leading: ChatAvatar(
                              name: p.displayName,
                              url: p.avatarUrl,
                              size: 44,
                            ),
                            title: Text(
                              p.displayName,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onTap: () => _open(p.userId),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// People the user blocked, with a way to undo it.
class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final blocked = ref.watch(blockedUsersProvider);

    return Scaffold(
      appBar: AppBar(
        leading: linkBack(context),
        title: Text(l10n.chatBlockedUsers),
      ),
      body: blocked.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(blockedUsersProvider),
        ),
        data: (people) => people.isEmpty
            ? EmptyView(icon: AppIcons.shieldCheck, message: l10n.chatNoBlocked)
            : ListView.builder(
                padding: const EdgeInsets.all(AppSpacing.page),
                itemCount: people.length,
                itemBuilder: (context, i) {
                  final p = people[i];
                  return Padding(
                    key: Key('blocked-${p.userId}'),
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        ChatAvatar(
                          name: p.displayName,
                          url: p.avatarUrl,
                          size: 44,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            p.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(
                          width: 120,
                          child: OutlinedButton(
                            key: Key('unblock-${p.userId}'),
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              try {
                                await ref
                                    .read(chatActionsProvider)
                                    .unblock(p.userId);
                              } on Object {
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(l10n.chatActionFailed),
                                  ),
                                );
                              }
                            },
                            child: Text(l10n.chatUnblock),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
