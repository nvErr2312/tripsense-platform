import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/app_buttons.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_dialog.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/app_tiles.dart';
import '../../../core/ui/destination_cover.dart';
import '../../../core/ui/page_header.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../trips/presentation/trips_controller.dart';
import '../data/planning_brief_repository.dart';
import '../domain/planner.dart';
import 'chat_menu.dart';
import 'itinerary_preview_screen.dart';
import 'planner_controller.dart';
import 'planner_widgets.dart';
import 'planning_brief_card.dart';

/// Body of the AI Planner tab.
class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key});

  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _inputFocus = FocusNode();

  @override
  void dispose() {
    _inputFocus.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  void _send([String? preset]) {
    final text = preset ?? _input.text;
    if (text.trim().isEmpty) return;
    _input.clear();
    ref.read(plannerControllerProvider.notifier).send(text);
  }

  Future<void> _openHistory() async {
    final picked = await showModalBottomSheet<PlannerChat>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _HistorySheet(),
    );
    if (picked != null && mounted) {
      await ref.read(plannerControllerProvider.notifier).open(picked);
    }
  }

  /// Once a plan is saved the assistant edits the trip itself, so the trip's
  /// own itinerary is the one to show, freshly loaded.
  void _openTrip(String tripId) {
    ref.invalidate(tripProvider(tripId));
    ref.invalidate(itineraryControllerProvider(tripId));
    context.push(Routes.trip(tripId));
  }

  Future<void> _openPreview(TripProposal proposal) async {
    final ask = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ItineraryPreviewScreen(proposal: proposal),
      ),
    );
    if (ask == true && mounted) _inputFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final state = ref.watch(plannerControllerProvider);
    ref.listen(plannerControllerProvider, (prev, next) {
      // The brief changes while the assistant replies.
      if ((prev?.sending ?? false) && !next.sending) {
        ref.invalidate(planningBriefProvider(next.chatId));
      }
      if (prev?.messages.length != next.messages.length ||
          (next.messages.isNotEmpty &&
              prev?.messages.lastOrNull?.text != next.messages.last.text)) {
        _toBottom();
      }
    });
    final notifier = ref.read(plannerControllerProvider.notifier);
    final latest = state.messages.expand((m) => m.proposals).lastOrNull;
    // A proposal still waiting to be saved comes first; after that, the trip.
    final pending = latest?.status == ProposalStatus.pending ? latest : null;
    final savedTrip = state.tripId ?? latest?.appliedTripId;

    return Column(
      children: [
        _Header(
          linked: state.tripId != null,
          onHistory: _openHistory,
          onPreview: pending != null
              ? () => _openPreview(pending)
              : savedTrip != null
              ? () => _openTrip(savedTrip)
              : latest != null
              ? () => _openPreview(latest)
              : null,
          onNew: state.sending || state.isEmpty ? null : notifier.startNew,
        ),
        Expanded(
          child: state.loading
              ? const LoadingView()
              : state.loadFailed
              ? ErrorView(
                  error: Exception(l10n.plannerLoadFailed),
                  onRetry: notifier.reload,
                )
              : state.isEmpty
              ? _Welcome(onPick: _send)
              : ListView.builder(
                  key: const Key('planner-messages'),
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.md,
                    AppSpacing.page,
                    AppSpacing.md,
                  ),
                  itemCount: state.messages.length,
                  itemBuilder: (_, i) {
                    final m = state.messages[i];
                    return PlannerBubble(
                      message: m,
                      toolName: i == state.messages.length - 1
                          ? state.toolName
                          : null,
                      onRetry: notifier.retry,
                    );
                  },
                ),
        ),
        PlanningBriefCard(chatId: state.chatId),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.background,
            border: Border(top: BorderSide(color: colors.border)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.sm,
              AppSpacing.page,
              AppSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('planner-input'),
                    controller: _input,
                    focusNode: _inputFocus,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: 4000,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: l10n.plannerInputHint,
                      counterText: '',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                if (state.sending)
                  RoundIconButton(
                    filled: false,
                    key: const Key('planner-stop'),
                    tooltip: l10n.plannerStop,
                    onPressed: notifier.stop,
                    icon: const Icon(AppIcons.stopFill),
                  )
                else
                  RoundIconButton(
                    key: const Key('planner-send'),
                    tooltip: l10n.plannerSend,
                    onPressed: _input.text.trim().isEmpty ? null : _send,
                    icon: const Icon(AppIcons.arrowUp),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.linked,
    required this.onHistory,
    required this.onPreview,
    required this.onNew,
  });

  final bool linked;
  final VoidCallback onHistory;

  /// Null until there is an itinerary to look at.
  final VoidCallback? onPreview;
  final VoidCallback? onNew;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.sm,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TabHeader(
            title: l10n.navAiPlanner,
            actions: [
              IconButton(
                key: const Key('planner-new'),
                tooltip: l10n.plannerNewChat,
                onPressed: onNew,
                icon: const Icon(AppIcons.pencilSimple),
              ),
              IconButton(
                key: const Key('planner-history'),
                tooltip: l10n.plannerHistory,
                onPressed: onHistory,
                icon: const Icon(AppIcons.clockCounterClockwise),
              ),
            ],
          ),
          // Appears once there is an itinerary (or a linked trip) to show.
          Row(
            children: [
              if (onPreview != null)
                TextButton.icon(
                  key: const Key('planner-preview'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: onPreview,
                  icon: const Icon(AppIcons.calendarDots, size: 18),
                  label: Text(l10n.plannerPreview),
                ),
              if (linked)
                Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.md),
                  child: Tooltip(
                    message: l10n.plannerLinkedTrip,
                    child: Icon(
                      AppIcons.linkSimple,
                      key: const Key('planner-linked'),
                      size: 20,
                      color: colors.brand,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onPick});

  final void Function(String) onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final suggestions = [
      l10n.plannerSuggestion1,
      l10n.plannerSuggestion2,
      l10n.plannerSuggestion3,
    ];
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.page),
      children: [
        const SizedBox(height: AppSpacing.lg),
        Align(
          alignment: Alignment.centerLeft,
          child: Icon(AppIcons.path, size: 32, color: colors.brand),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(l10n.plannerWelcomeTitle, style: theme.textTheme.displayLarge),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.plannerWelcomeHint,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.mutedForeground,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        for (var i = 0; i < suggestions.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppCard(
              child: InkWell(
                key: Key('planner-suggestion-$i'),
                onTap: () => onPick(suggestions[i]),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        child: SizedBox.square(
                          dimension: 48,
                          child: destinationAsset(suggestions[i]) == null
                              ? const PlaceholderTile(
                                  AppIcons.mapTrifold,
                                  iconSize: 22,
                                )
                              : Image.asset(
                                  destinationAsset(suggestions[i])!,
                                  fit: BoxFit.cover,
                                  cacheWidth: 160,
                                ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          suggestions[i],
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Icon(
                        AppIcons.arrowUp,
                        size: 18,
                        color: colors.mutedForeground,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _HistorySheet extends ConsumerWidget {
  const _HistorySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final chats = ref.watch(plannerChatsProvider);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                0,
                AppSpacing.page,
                AppSpacing.sm,
              ),
              child: Text(
                l10n.plannerHistory,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Flexible(child: _HistoryList(chats: chats)),
          ],
        ),
      ),
    );
  }
}

class _HistoryList extends ConsumerWidget {
  const _HistoryList({required this.chats});

  final AsyncValue<List<PlannerChat>> chats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return chats.when(
      loading: () => const SizedBox(height: 160, child: LoadingView()),
      error: (e, _) => ErrorView(
        error: e,
        onRetry: () => ref.invalidate(plannerChatsProvider),
      ),
      data: (items) => items.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: EmptyView(
                icon: AppIcons.clockCounterClockwise,
                message: l10n.plannerHistoryEmpty,
              ),
            )
          : ListView.builder(
              shrinkWrap: true,
              itemCount: items.length,
              itemBuilder: (_, i) {
                final chat = items[i];
                return AppListTile(
                  key: Key('planner-chat-${chat.id}'),
                  leading: Icon(
                    chat.tripId == null
                        ? AppIcons.chatCircle
                        : AppIcons.suitcaseRolling,
                  ),
                  title: Text(
                    chat.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: PlannerChatMenu(
                    chat: chat,
                    onDelete: () => _confirmDelete(context, ref, chat),
                  ),
                  onTap: () => Navigator.of(context).pop(chat),
                );
              },
            ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    PlannerChat chat,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        title: Text(l10n.plannerDeleteTitle),
        content: Text(l10n.plannerDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          FilledButton(
            key: const Key('planner-delete-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.plannerDelete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await deletePlannerChat(ref, chat);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.errUnknown)));
    }
  }
}
