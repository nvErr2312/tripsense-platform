import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Creates a collection, or renames [existing]. Returns nothing: the
/// controller's list is the source of truth.
Future<void> editCollection(
  BuildContext context,
  WidgetRef ref, [
  PlaceCollection? existing,
]) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) =>
        _NameDialog(initial: existing?.name ?? '', renaming: existing != null),
  );
  if (name == null || name.isEmpty || !context.mounted) return;
  final notifier = ref.read(collectionsControllerProvider.notifier);
  try {
    if (existing == null) {
      await notifier.create(name);
    } else {
      await notifier.rename(existing.id, name);
    }
  } on Object catch (e) {
    if (context.mounted) _showError(context, e);
  }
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

/// Owns its text controller so it is disposed only after the dialog is gone.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial, required this.renaming});

  final String initial;
  final bool renaming;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppDialog(
      title: Text(
        widget.renaming ? l10n.collectionRename : l10n.collectionCreate,
      ),
      content: TextField(
        key: const Key('collection-name'),
        controller: _controller,
        autofocus: true,
        maxLength: maxCollectionNameLength,
        decoration: InputDecoration(hintText: l10n.collectionNameHint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const Key('collection-save'),
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
