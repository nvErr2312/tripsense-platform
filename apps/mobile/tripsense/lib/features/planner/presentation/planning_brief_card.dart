import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/app_tokens.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/app_tiles.dart';
import '../../../core/ui/picker_field.dart';
import '../../../core/ui/snack.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../data/planning_brief_repository.dart';

/// Compact summary of what the assistant knows about the trip being planned
/// (where / when / who / budget) with edit, cancel and retry.
class PlanningBriefCard extends ConsumerWidget {
  const PlanningBriefCard({super.key, required this.chatId});

  final String chatId;

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() action,
  ) async {
    try {
      await action();
      ref.invalidate(planningBriefProvider(chatId));
    } on Object catch (e) {
      if (context.mounted) showFailureSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brief = ref.watch(planningBriefProvider(chatId)).value;
    if (brief == null || !brief.isActive) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final repo = ref.read(planningBriefRepositoryProvider);

    Widget chip(IconData icon, String? value, String key) {
      final missing = value == null;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: missing ? colors.amberSoft : colors.emeraldSoft,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: missing ? colors.amber : colors.emerald,
            ),
            const SizedBox(width: 4),
            Text(
              value ?? key,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.foreground,
              ),
            ),
          ],
        ),
      );
    }

    final when = brief.startDate == null || brief.endDate == null
        ? null
        : formatDateRange(context, brief.startDate!, brief.endDate!);
    final who = brief.adults == null
        ? null
        : l10n.restaurantParties(brief.adults!, brief.children ?? 0);
    final budget = brief.flexibleBudget
        ? l10n.briefBudgetFlexible
        : (brief.budgetAmount == null
              ? null
              : formatVnd(context, brief.budgetAmount!));

    return Container(
      key: const Key('planning-brief'),
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(AppIcons.mapTrifold, size: 18, color: colors.brand),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.briefTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (brief.status == 'CREATING_TRIP')
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              chip(AppIcons.mapPin, brief.destination, l10n.briefWhere),
              chip(AppIcons.calendarCheck, when, l10n.briefWhen),
              chip(AppIcons.users, who, l10n.briefWho),
              chip(AppIcons.wallet, budget, l10n.briefBudget),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (brief.canRetry)
                TextButton(
                  key: const Key('brief-retry'),
                  onPressed: () => _run(context, ref, () => repo.retry(chatId)),
                  child: Text(l10n.commonRetry),
                ),
              TextButton(
                key: const Key('brief-cancel'),
                onPressed: () => _run(context, ref, () => repo.cancel(chatId)),
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                key: const Key('brief-edit'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                onPressed: () async {
                  final patch = await showModalBottomSheet<PlanningBriefPatch>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    showDragHandle: true,
                    builder: (_) => _BriefSheet(brief: brief),
                  );
                  if (patch == null || !context.mounted) return;
                  await _run(
                    context,
                    ref,
                    () => repo.patch(chatId, brief, patch),
                  );
                },
                child: Text(l10n.briefEdit),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BriefSheet extends StatefulWidget {
  const _BriefSheet({required this.brief});

  final PlanningBrief brief;

  @override
  State<_BriefSheet> createState() => _BriefSheetState();
}

class _BriefSheetState extends State<_BriefSheet> {
  late final _destination = TextEditingController(
    text: widget.brief.destination ?? '',
  );
  late final _budget = TextEditingController(
    text: widget.brief.budgetAmount?.round().toString() ?? '',
  );
  late DateTimeRange? _range =
      widget.brief.startDate == null || widget.brief.endDate == null
      ? null
      : DateTimeRange(
          start: widget.brief.startDate!,
          end: widget.brief.endDate!,
        );
  late int _adults = widget.brief.adults ?? 2;
  late int _children = widget.brief.children ?? 0;
  late bool _flexible = widget.brief.flexibleBudget;

  @override
  void dispose() {
    _destination.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _pickDates() async {
    final now = dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      cancelText: AppLocalizations.of(context).commonCancel,
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
      initialDateRange: _range,
    );
    if (picked != null) setState(() => _range = picked);
  }

  Widget _stepper(
    String label,
    int value,
    ValueChanged<int> onChanged,
    int min,
  ) => Row(
    children: [
      Expanded(child: Text(label)),
      IconButton(
        icon: const Icon(AppIcons.minusCircle),
        onPressed: value > min ? () => onChanged(value - 1) : null,
      ),
      SizedBox(width: 24, child: Center(child: Text('$value'))),
      IconButton(
        icon: const Icon(AppIcons.plusCircle),
        onPressed: value < 20 ? () => onChanged(value + 1) : null,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
        left: AppSpacing.page,
        right: AppSpacing.page,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.briefTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              key: const Key('brief-destination'),
              controller: _destination,
              decoration: InputDecoration(labelText: l10n.briefWhere),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              key: const Key('brief-dates'),
              style: pickerFieldStyle(context),
              onPressed: _pickDates,
              icon: const Icon(AppIcons.calendarCheck),
              label: Text(
                _range == null
                    ? l10n.tripFormPickDates
                    : formatDateRange(context, _range!.start, _range!.end),
              ),
            ),
            _stepper(
              l10n.inquiryAdults,
              _adults,
              (v) => setState(() => _adults = v),
              1,
            ),
            _stepper(
              l10n.inquiryChildren,
              _children,
              (v) => setState(() => _children = v),
              0,
            ),
            AppSwitchTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.briefBudgetFlexible),
              value: _flexible,
              onChanged: (v) => setState(() => _flexible = v),
            ),
            if (!_flexible)
              TextField(
                key: const Key('brief-budget'),
                controller: _budget,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(labelText: l10n.tripFormBudget),
              ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              key: const Key('brief-save'),
              onPressed: () => Navigator.pop(
                context,
                PlanningBriefPatch(
                  destination: _destination.text,
                  startDate: _range?.start,
                  endDate: _range?.end,
                  adults: _adults,
                  children: _children,
                  budgetAmount: _flexible ? null : num.tryParse(_budget.text),
                  flexibleBudget: _flexible,
                ),
              ),
              child: Text(l10n.itemFormSave),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }
}
