import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/ui/failure_message.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../domain/planner.dart';
import 'planner_controller.dart';

/// Renders the light markdown the assistant uses: `**bold**`, `*italic*`, `#`
/// headings and `-`/`*` bullets. Anything else shows as plain text.
class AssistantText extends StatelessWidget {
  const AssistantText(this.text, {super.key});

  final String text;

  /// Group 1 is bold, group 2 italic. A lone `*` (as in `2 * 3`) stays text.
  static final _emphasis = RegExp(
    r'\*\*(.+?)\*\*|(?<![*\w])\*(?![*\s])([^*]+?)(?<!\s)\*(?![*\w])',
  );
  static final _link = RegExp(r'\[([^\]]+)\]\(([^)]*)\)');

  /// Markdown links are not tappable here: keep the label only, so the AI's
  /// `[Place](#place:Place)` references never leak raw syntax into the chat.
  static String _stripLinks(String line) =>
      line.replaceAllMapped(_link, (m) => m.group(1)!);

  List<InlineSpan> _inline(String raw, TextStyle? base) {
    final line = _stripLinks(raw);
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _emphasis.allMatches(line)) {
      if (m.start > last) {
        spans.add(TextSpan(text: line.substring(last, m.start)));
      }
      final bold = m.group(1);
      spans.add(
        TextSpan(
          text: bold ?? m.group(2),
          style: bold != null
              ? const TextStyle(fontWeight: FontWeight.w700)
              : const TextStyle(fontStyle: FontStyle.italic),
        ),
      );
      last = m.end;
    }
    if (last < line.length) spans.add(TextSpan(text: line.substring(last)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyMedium?.copyWith(height: 1.45);
    final children = <Widget>[];
    for (final raw in text.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty || line.trim() == '---') {
        children.add(const SizedBox(height: AppSpacing.sm));
        continue;
      }
      final heading = RegExp(r'^#{1,6}\s+(.*)$').firstMatch(line.trim());
      final bullet = RegExp(r'^\s*[-*•]\s+(.*)$').firstMatch(line);
      if (heading != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              heading.group(1)!.replaceAll('**', ''),
              style: base?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        );
      } else if (bullet != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text('•', style: base),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: _inline(bullet.group(1)!, base)),
                    style: base,
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        children.add(
          Text.rich(TextSpan(children: _inline(line, base)), style: base),
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

class PlannerBubble extends StatelessWidget {
  const PlannerBubble({
    super.key,
    required this.message,
    required this.toolName,
    required this.onRetry,
  });

  final PlannerMessage message;
  final String? toolName;
  final VoidCallback onRetry;

  String _toolLabel(AppLocalizations l10n) => switch (toolName) {
    'searchPlaces' ||
    'prepareTripCandidates' ||
    'recommendPlaces' => l10n.plannerToolSearch,
    'updateTripPlanningBrief' => l10n.plannerToolBrief,
    'createTripProposal' => l10n.plannerToolProposal,
    'getWeather' => l10n.plannerToolWeather,
    null => l10n.plannerThinking,
    _ => l10n.plannerToolGeneric,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final isUser = message.role == PlannerRole.user;
    final waiting = message.streaming && message.text.isEmpty;

    final bubble = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.86,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: isUser ? colors.primary : colors.card,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(AppRadius.card),
          topRight: const Radius.circular(AppRadius.card),
          bottomLeft: Radius.circular(isUser ? AppRadius.card : 6),
          bottomRight: Radius.circular(isUser ? 6 : AppRadius.card),
        ),
        border: isUser ? null : Border.all(color: colors.border),
      ),
      child: isUser
          ? Text(
              message.text,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.primaryForeground,
                height: 1.4,
              ),
            )
          : waiting
          ? _Working(label: _toolLabel(l10n))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.text.isNotEmpty) AssistantText(message.text),
                if (message.streaming && toolName != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: _Working(label: _toolLabel(l10n)),
                  ),
              ],
            ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: isUser
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (isUser || message.text.isNotEmpty || message.streaming) bubble,
          for (final proposal in message.proposals)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: ProposalCard(proposal: proposal),
            ),
          if (message.failed)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 16,
                    color: colors.destructive,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    l10n.plannerReplyFailed,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.destructive),
                  ),
                  TextButton(
                    key: const Key('planner-retry'),
                    onPressed: onRetry,
                    child: Text(l10n.plannerRetry),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Working extends StatelessWidget {
  const _Working({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: colors.mutedForeground,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          '$label…',
          key: const Key('planner-working'),
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colors.mutedForeground),
        ),
      ],
    );
  }
}

/// A drafted itinerary with the action to turn it into (or add it to) a trip.
class ProposalCard extends ConsumerStatefulWidget {
  const ProposalCard({super.key, required this.proposal});

  final TripProposal proposal;

  @override
  ConsumerState<ProposalCard> createState() => _ProposalCardState();
}

class _ProposalCardState extends ConsumerState<ProposalCard> {
  bool _busy = false;
  bool _expanded = false;

  Future<void> _apply() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(plannerControllerProvider.notifier);
    final linked = ref.read(plannerControllerProvider).tripId != null;
    DateTime? start;
    if (!linked) {
      final now = DateTime.now();
      start = await showDatePicker(
        context: context,
        helpText: l10n.plannerPickStart,
        initialDate: now.add(const Duration(days: 1)),
        firstDate: now,
        lastDate: now.add(const Duration(days: 730)),
      );
      if (start == null || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await controller.apply(widget.proposal, startDate: start);
      messenger.showSnackBar(
        SnackBar(
          content: Text(linked ? l10n.plannerAdded : l10n.plannerCreated),
        ),
      );
    } on Object catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is AppFailure ? failureMessage(l10n, error) : l10n.errUnknown,
          ),
        ),
      );
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final p = widget.proposal;
    final applied = p.status != ProposalStatus.pending;
    final linked = ref.watch(
      plannerControllerProvider.select((s) => s.tripId != null),
    );

    return Container(
      key: Key('proposal-${p.id}'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: colors.border.withValues(alpha: 0.6)),
        boxShadow: AppShadows.soft,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.lg),
            color: colors.accent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.place_outlined,
                      size: 16,
                      color: colors.mutedForeground,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${p.destination} · ${l10n.plannerProposalMeta(p.durationDays, p.activityCount)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.mutedForeground,
                        ),
                      ),
                    ),
                  ],
                ),
                if (p.estimatedBudget != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      _groupDigits(p.estimatedBudget!),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (p.summary != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                0,
              ),
              child: Text(
                p.summary!,
                maxLines: _expanded ? null : 3,
                overflow: _expanded ? null : TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          if (_expanded)
            for (final day in p.days) _DayBlock(day: day),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: Key('proposal-toggle-${p.id}'),
                    onPressed: () => setState(() => _expanded = !_expanded),
                    icon: Icon(
                      _expanded ? Icons.expand_less : Icons.expand_more,
                    ),
                    label: Text(
                      _expanded
                          ? MaterialLocalizations.of(context).closeButtonLabel
                          : l10n.plannerProposalMeta(
                              p.durationDays,
                              p.activityCount,
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                if (applied && p.appliedTripId != null)
                  SizedBox(
                    child: FilledButton.tonalIcon(
                      key: Key('proposal-open-${p.id}'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () =>
                          context.push(Routes.trip(p.appliedTripId!)),
                      icon: const Icon(Icons.check_circle_outline),
                      label: Text(l10n.plannerOpenTrip),
                    ),
                  )
                else
                  SizedBox(
                    child: FilledButton(
                      key: Key('proposal-apply-${p.id}'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: _busy ? null : _apply,
                      child: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              linked
                                  ? l10n.plannerProposalAdd
                                  : l10n.plannerProposalCreate,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DayBlock extends StatelessWidget {
  const _DayBlock({required this.day});

  final ProposalDay day;

  IconData _icon(String? category) => switch (category) {
    'FOOD' => Icons.restaurant_outlined,
    'CAFE' => Icons.local_cafe_outlined,
    'STAY' => Icons.hotel_outlined,
    'BEACH' => Icons.beach_access_outlined,
    'ATTRACTION' => Icons.photo_camera_outlined,
    _ => Icons.local_activity_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.plannerDayTitle(day.dayNumber, day.theme),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final a in day.activities)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(_icon(a.category), size: 18, color: colors.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.title,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (a.timeSlot != null || a.estimatedCost != null)
                          Text(
                            [?a.timeSlot, ?a.estimatedCost].join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.mutedForeground,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "3000000 VNĐ" -> "3.000.000 VNĐ" (digit runs of 4+ only).
String _groupDigits(String text) => text.replaceAllMapped(
  RegExp(r'\d{4,}'),
  (m) =>
      m.group(0)!.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.'),
);
