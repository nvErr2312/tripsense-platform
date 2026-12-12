import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/app_tokens.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_chip.dart';
import '../../../core/ui/snack.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../auth/presentation/session_controller.dart';
import '../../onboarding/data/onboarding_repository_impl.dart';
import '../../onboarding/domain/onboarding_catalog.dart';
import '../../onboarding/domain/onboarding_profile.dart';
import '../../onboarding/presentation/option_labels.dart';

/// What the traveler told the app at sign-up, shown and editable afterwards.
final travelPreferencesProvider =
    FutureProvider.autoDispose<OnboardingProfile?>((ref) async {
      final session = ref.watch(sessionControllerProvider);
      if (session is! SessionAuthenticated) return null;
      return ref.watch(onboardingRepositoryProvider).load();
    }, retry: (_, _) => null);

String _dimensionLabel(AppLocalizations l10n, String dimension) =>
    switch (dimension) {
      Dimension.travelParty => l10n.prefsParty,
      Dimension.budgetTier => l10n.prefsBudget,
      Dimension.stayStyle => l10n.prefsStay,
      Dimension.foodStyle => l10n.prefsFood,
      _ => l10n.prefsActivity,
    };

/// The preferences card on the profile. Nothing when they cannot be read.
class TravelPreferencesCard extends ConsumerWidget {
  const TravelPreferencesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final profile = ref.watch(travelPreferencesProvider).value;
    if (profile == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.prefsTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  key: const Key('prefs-edit'),
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    useRootNavigator: true,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => _PreferencesSheet(profile: profile),
                  ),
                  child: Text(l10n.prefsEdit),
                ),
              ],
            ),
            for (final step in preferenceSteps)
              if ((profile.selections[step.dimension] ?? const []).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  // One line each: the card stays short above the posts.
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          _dimensionLabel(l10n, step.dimension),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          profile.selections[step.dimension]!
                              .map((code) => optionLabel(l10n, code))
                              .join(', '),
                          style: theme.textTheme.bodyMedium,
                        ),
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

class _PreferencesSheet extends ConsumerStatefulWidget {
  const _PreferencesSheet({required this.profile});

  final OnboardingProfile profile;

  @override
  ConsumerState<_PreferencesSheet> createState() => _PreferencesSheetState();
}

class _PreferencesSheetState extends ConsumerState<_PreferencesSheet> {
  late final Map<String, List<String>> _chosen = {
    for (final entry in widget.profile.selections.entries)
      entry.key: [...entry.value],
  };
  bool _saving = false;

  void _toggle(PreferenceStep step, String code) => setState(() {
    final current = _chosen[step.dimension] ?? [];
    if (step.single) {
      _chosen[step.dimension] = [code];
    } else if (!current.contains(code)) {
      _chosen[step.dimension] = [...current, code];
    } else if (current.length > 1) {
      // Keep one: the profile was completed with an answer here.
      _chosen[step.dimension] = [...current]..remove(code);
    }
  });

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    final p = widget.profile;
    try {
      await ref
          .read(onboardingRepositoryProvider)
          .save(
            OnboardingSaveRequest(
              version: p.version,
              selections: _chosen,
              visited: p.visited,
              wantToVisit: p.wantToVisit,
              attributes: p.attributes,
              freeText: p.freeText.isEmpty ? null : p.freeText,
            ),
          );
      ref.invalidate(travelPreferencesProvider);
      if (!mounted) return;
      showTextSnack(context, l10n.prefsSaved);
      navigator.pop();
    } on Object catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showFailureSnack(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                ),
                children: [
                  Text(l10n.prefsTitle, style: theme.textTheme.titleLarge),
                  for (final step in preferenceSteps) ...[
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      _dimensionLabel(l10n, step.dimension),
                      style: theme.textTheme.titleSmall,
                    ),
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        // Choices typed at sign-up stay on offer.
                        for (final code in {
                          ...step.options,
                          ...?_chosen[step.dimension],
                        })
                          AppChip(
                            key: Key('pref-${step.dimension}-$code'),
                            label: Text(optionLabel(l10n, code)),
                            selected:
                                _chosen[step.dimension]?.contains(code) ??
                                false,
                            onSelected: (_) => _toggle(step, code),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.page),
              child: FilledButton(
                key: const Key('prefs-save'),
                onPressed: _saving ? null : _save,
                child: Text(l10n.prefsSave),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
