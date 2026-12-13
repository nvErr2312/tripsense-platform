import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/app_tokens.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/ui/app_dialog.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/failure_message.dart';
import '../../../core/ui/sections.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../domain/collections.dart';
import 'collections_controller.dart';

void _showError(BuildContext context, Object error) {
  final l10n = AppLocalizations.of(context);
  final failure = error is AppFailure
      ? error
      : const AppFailure(type: AppFailureType.unknown);
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(failureMessage(l10n, failure))));
}

/// Creates a collection, or renames [existing]. Returns the new collection
/// after a create so the caller can open it.
Future<PlaceCollection?> editCollection(
  BuildContext context,
  WidgetRef ref, [
  PlaceCollection? existing,
]) async {
  final name = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) =>
        _NameSheet(initial: existing?.name ?? '', renaming: existing != null),
  );
  if (name == null || !context.mounted) return null;
  final notifier = ref.read(collectionsControllerProvider.notifier);
  try {
    if (existing == null) return await notifier.create(name);
    await notifier.rename(existing.id, name);
  } on Object catch (e) {
    if (context.mounted) _showError(context, e);
  }
  return null;
}

/// Asks first; true once the collection is gone.
Future<bool> deleteCollection(
  BuildContext context,
  WidgetRef ref,
  PlaceCollection collection,
) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      title: Text(l10n.collectionDelete),
      content: Text(l10n.collectionDeleteHint),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const Key('collection-confirm-delete'),
          onPressed: () => Navigator.of(context).pop(true),
          child: MenuLabel(AppIcons.trash, l10n.commonDelete),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  try {
    await ref
        .read(collectionsControllerProvider.notifier)
        .delete(collection.id);
    return true;
  } on Object catch (e) {
    if (context.mounted) _showError(context, e);
    return false;
  }
}

/// Sits on top of the keyboard. Owns its text controller so it is disposed
/// only after the sheet is gone.
class _NameSheet extends StatefulWidget {
  const _NameSheet({required this.initial, required this.renaming});

  final String initial;
  final bool renaming;

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.page,
        right: AppSpacing.page,
        bottom:
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom +
            AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.renaming ? l10n.collectionRename : l10n.collectionCreate,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const Key('collection-name'),
            controller: _controller,
            autofocus: true,
            maxLength: maxCollectionNameLength,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            // The counter only matters once the limit is close.
            buildCounter:
                (_, {required currentLength, required isFocused, maxLength}) =>
                    currentLength < maxCollectionNameLength - 20
                    ? null
                    : Text('$currentLength/$maxLength'),
            decoration: InputDecoration(hintText: l10n.collectionNameExample),
          ),
          const SizedBox(height: AppSpacing.md),
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (_, value, _) => FilledButton(
              key: const Key('collection-save'),
              onPressed: value.text.trim().isEmpty ? null : _submit,
              child: Text(
                widget.renaming ? l10n.commonSave : l10n.commonCreate,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
