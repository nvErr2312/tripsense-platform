import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/app_tokens.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../domain/trips.dart';
import 'trip_labels.dart';
import 'trips_controller.dart';

Future<void> showAddItemSheet(
  BuildContext context,
  String tripId,
  String dayId,
) => showModalBottomSheet<void>(
  useRootNavigator: true,
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => AddItemSheet(tripId: tripId, dayId: dayId),
);

/// Bottom sheet to add an activity to one itinerary day.
class AddItemSheet extends ConsumerStatefulWidget {
  const AddItemSheet({super.key, required this.tripId, required this.dayId});

  final String tripId;
  final String dayId;

  @override
  ConsumerState<AddItemSheet> createState() => _AddItemSheetState();
}

class _AddItemSheetState extends ConsumerState<AddItemSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _notes = TextEditingController();
  ItineraryItemType _type = ItineraryItemType.activity;
  TimeOfDay? _start;
  TimeOfDay? _end;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime:
          (start ? _start : _end) ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked != null) setState(() => start ? _start = picked : _end = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(itineraryControllerProvider(widget.tripId).notifier)
          .addItem(
            widget.dayId,
            NewItineraryItem(
              title: _title.text,
              type: _type,
              startTime: _start == null ? null : timeOfDayWire(_start!),
              endTime: _end == null ? null : timeOfDayWire(_end!),
              notes: _notes.text,
            ),
          );
      if (mounted) Navigator.pop(context);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showFailureSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    Widget timeButton(String label, TimeOfDay? value, bool start) => Expanded(
      child: OutlinedButton(
        key: Key(start ? 'item-start' : 'item-end'),
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
        onPressed: () => _pickTime(start: start),
        child: Text(value == null ? label : value.format(context)),
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        0,
        AppSpacing.page,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.page,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.tripAddItem,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final type in ItineraryItemType.values)
                    ChoiceChip(
                      key: Key('item-type-${type.name}'),
                      label: Text(itemTypeLabel(l10n, type)),
                      showCheckmark: false,
                      selected: _type == type,
                      onSelected: (_) => setState(() => _type = type),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                key: const Key('item-title'),
                controller: _title,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? l10n.validationRequired
                    : null,
                decoration: InputDecoration(labelText: l10n.tripItemTitle),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  timeButton(l10n.tripItemStart, _start, true),
                  const SizedBox(width: AppSpacing.md),
                  timeButton(l10n.tripItemEnd, _end, false),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                key: const Key('item-notes'),
                controller: _notes,
                maxLines: 2,
                decoration: InputDecoration(labelText: l10n.tripItemNotes),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                key: const Key('item-submit'),
                onPressed: _saving ? null : _submit,
                child: Text(l10n.commonCreate),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
