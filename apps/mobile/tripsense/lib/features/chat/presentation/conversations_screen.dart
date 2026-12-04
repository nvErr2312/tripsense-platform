import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../collections/presentation/collections_controller.dart';
import '../domain/chat.dart';
import 'chat_controller.dart';
import 'chat_widgets.dart';

/// "Chat" bottom tab: message requests first, then conversations.
class ConversationsScreen extends ConsumerWidget {
  const ConversationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final state = ref.watch(conversationsControllerProvider);
    final notifier = ref.read(conversationsControllerProvider.notifier);

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.chatTitle,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontSize: 26,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            IconButton(
              key: const Key('chat-blocked'),
              tooltip: l10n.chatBlockedUsers,
              onPressed: () => context.push(Routes.chatBlocked),
              icon: const Icon(AppIcons.prohibit),
            ),
            IconButton.filled(
              key: const Key('chat-new'),
              tooltip: l10n.chatNew,
              style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => context.push(Routes.chatNew),
              icon: const Icon(AppIcons.pencilSimple),
            ),
          ],
        ),
        Text(
          l10n.chatDescription,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.mutedForeground,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
    );

    return state.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(error: e, onRetry: notifier.refresh),
      data: (page) {
        final requests = [
          for (final c in page.items)
            if (c.isIncomingRequest) c,
        ];
        final others = [
          for (final c in page.items)
            if (!c.isIncomingRequest && c.state != ConversationState.declined)
              c,
        ];
        if (requests.isEmpty && others.isEmpty) {
          return RefreshIndicator(
            onRefresh: notifier.refresh,
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.page),
              children: [
                header,
                const SizedBox(height: AppSpacing.xxl),
                EmptyView(
                  icon: AppIcons.chatCircle,
                  message: '${l10n.chatEmptyTitle}\n${l10n.chatEmptyHint}',
                ),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: notifier.refresh,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 400) notifier.loadMore();
              return false;
            },
            child: ListView(
              key: const Key('conversations-list'),
              padding: const EdgeInsets.all(AppSpacing.page),
              children: [
                header,
                if (requests.isNotEmpty) ...[
                  Text(
                    '${l10n.chatRequests} (${requests.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (final c in requests) ConversationTile(conversation: c),
                  const SizedBox(height: AppSpacing.lg),
                ],
                for (final c in others) ConversationTile(conversation: c),
              ],
            ),
          ),
        );
      },
    );
  }
}

class ConversationTile extends ConsumerWidget {
  const ConversationTile({super.key, required this.conversation});

  final Conversation conversation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final l10n = AppLocalizations.of(context);
    final ownId = ref.watch(signedInUserIdProvider);
    final last = conversation.lastMessage;
    final unread = conversation.unreadCount > 0;
    final preview = conversation.isIncomingRequest
        ? l10n.chatRequestFrom(conversation.peer.displayName)
        : [
            if (last != null && last.senderId == ownId) '↪',
            last?.previewText ?? '',
          ].where((s) => s.isNotEmpty).join(' ');

    return InkWell(
      key: Key('conversation-${conversation.id}'),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      onTap: () => context.push(Routes.chatThread(conversation.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          children: [
            ChatAvatar(
              name: conversation.peer.displayName,
              url: conversation.peer.avatarUrl,
              online: conversation.online,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          conversation.peer.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: unread
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (conversation.muted)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            AppIcons.bellSlash,
                            size: 14,
                            color: colors.mutedForeground,
                          ),
                        ),
                      Text(
                        formatChatTime(context, conversation.updatedAt),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: unread
                              ? colors.primary
                              : colors.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: unread
                                ? colors.foreground
                                : colors.mutedForeground,
                            fontWeight: unread
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (unread)
                        Container(
                          key: Key('unread-${conversation.id}'),
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.primary,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            conversation.unreadCount > 99
                                ? '99+'
                                : '${conversation.unreadCount}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primaryForeground,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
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
