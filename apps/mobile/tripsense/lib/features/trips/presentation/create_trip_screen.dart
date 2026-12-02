import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../domain/trips.dart';
import 'trip_labels.dart';
import 'trips_controller.dart';

/// Form to create a trip (`POST /api/trips`), then opens its detail.
class CreateTripScreen extends ConsumerStatefulWidget {
  const CreateTripScreen({super.key});

  @override
  ConsumerState<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _CreateTripScreenState extends ConsumerState<CreateTripScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _destination = TextEditingController();
  final _travelers = TextEditingController();
  final _budget = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _start;
  DateTime? _end;
  bool _datesInvalid = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _destination.dispose();
    _travelers.dispose();
    _budget.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool start}) async {
    final now = DateTime.now();
    final initial = (start ? _start : _end) ?? _start ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
        if (_end != null && _end!.isBefore(picked)) _end = picked;
      } else {
        _end = picked;
      }
      _datesInvalid = false;
    });
  }

  String? _required(String? value) => (value == null || value.trim().isEmpty)
      ? AppLocalizations.of(context).validationRequired
      : null;

  String? _optionalNumber(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = num.tryParse(value.trim());
    return parsed == null || parsed <= 0
        ? AppLocalizations.of(context).tripNumberInvalid
        : null;
  }

  Future<void> _submit() async {
    final valid = _formKey.currentState!.validate();
    final start = _start;
    final end = _end;
    if (start == null || end == null || end.isBefore(start)) {
      setState(() => _datesInvalid = true);
      return;
    }
    if (!valid) return;

    setState(() => _saving = true);
    try {
      final trip = await ref
          .read(tripsControllerProvider.notifier)
          .create(
            NewTrip(
              name: _name.text,
              destinationName: _destination.text,
              startDate: isoDate(start),
              endDate: isoDate(end),
              travelerCount: int.tryParse(_travelers.text.trim()),
              budgetAmount: num.tryParse(_budget.text.trim()),
              notes: _notes.text,
            ),
          );
      if (!mounted) return;
      context.pushReplacement(Routes.trip(trip.id), extra: trip);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showFailureSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    Widget dateField(String label, DateTime? value, bool start) => Expanded(
      child: OutlinedButton(
        key: Key(start ? 'trip-start' : 'trip-end'),
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 56)),
        onPressed: () => _pick(start: start),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelSmall),
            Text(
              value == null ? l10n.tripPickDate : formatDate(isoDate(value)),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.tripCreateTitle)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.page),
            children: [
              TextFormField(
                key: const Key('trip-name'),
                controller: _name,
                textInputAction: TextInputAction.next,
                validator: _required,
                decoration: InputDecoration(labelText: l10n.tripFieldName),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                key: const Key('trip-destination'),
                controller: _destination,
                textInputAction: TextInputAction.next,
                validator: _required,
                decoration: InputDecoration(
                  labelText: l10n.tripFieldDestination,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  dateField(l10n.tripFieldStart, _start, true),
                  const SizedBox(width: AppSpacing.md),
                  dateField(l10n.tripFieldEnd, _end, false),
                ],
              ),
              if (_datesInvalid)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    _start == null || _end == null
                        ? l10n.validationRequired
                        : l10n.tripDatesInvalid,
                    key: const Key('trip-dates-error'),
                    style: TextStyle(color: context.colors.destructive),
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('trip-travelers'),
                      controller: _travelers,
                      keyboardType: TextInputType.number,
                      validator: _optionalNumber,
                      decoration: InputDecoration(
                        labelText: l10n.tripFieldTravelers,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      key: const Key('trip-budget'),
                      controller: _budget,
                      keyboardType: TextInputType.number,
                      validator: _optionalNumber,
                      decoration: InputDecoration(
                        labelText: l10n.tripFieldBudget,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                key: const Key('trip-notes'),
                controller: _notes,
                maxLines: 3,
                decoration: InputDecoration(labelText: l10n.tripFieldNotes),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                key: const Key('trip-submit'),
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.tripCreateSubmit),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
