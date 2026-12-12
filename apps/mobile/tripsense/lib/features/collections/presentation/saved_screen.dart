import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/action_menu.dart';
import '../../../core/ui/app_chip.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/page_header.dart';
import '../../../core/ui/sections.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../places/domain/place_tools.dart';
import '../../places/presentation/widgets/place_card.dart';
import 'collection_actions.dart';
import 'collections_controller.dart';
import 'widgets/save_button.dart';

/// Saved places list (optionally for one collection), with pull to refresh
/// and infinite scroll.
class SavedPlacesList extends ConsumerWidget {
  const SavedPlacesList({
    super.key,
    this.collectionId,
    this.header,
    this.query = '',
  });

  final String? collectionId;
  final Widget? header;

  /// Client-side filter over the loaded places (diacritic-insensitive).
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = savedPlacesProvider(collectionId);
    final saved = ref.watch(provider);
    final notifier = ref.read(provider.notifier);

    return saved.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(error: e, onRetry: notifier.refresh),
      data: (list) {
        final items = filterSaved(list.items, query);
        if (items.isEmpty) {
          return RefreshIndicator(
            onRefresh: notifier.refresh,
            child: ListView(
              children: [
                if (header != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.sm,
                      AppSpacing.page,
                      0,
                    ),
                    child: header,
                  ),
                const SizedBox(height: AppSpacing.xxl),
                EmptyView(
                  icon: AppIcons.bookmarkSimple,
                  message: list.items.isEmpty
                      ? '${l10n.savedEmptyTitle}\n${l10n.savedEmptyHint}'
                      : l10n.savedSearchEmpty,
                ),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: notifier.refresh,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 600) notifier.loadMore();
              return false;
            },
            child: ListView.separated(
              key: const Key('saved-list'),
              padding: EdgeInsets.fromLTRB(
                AppSpacing.page,
                header == null ? AppSpacing.page : AppSpacing.sm,
                AppSpacing.page,
                AppSpacing.page,
              ),
              itemCount: items.length + (header == null ? 0 : 1),
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.lg),
              itemBuilder: (context, i) {
                if (header != null && i == 0) return header!;
                final item = items[i - (header == null ? 0 : 1)];
                return PlaceCard(
                  place: item.place,
                  trailing: SaveButton(place: item.place),
                  onTap: () => context.push(
                    Routes.place(item.place.id),
                    extra: item.place,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// "Saved" bottom tab: collection filter chips + saved places.
class SavedScreen extends ConsumerStatefulWidget {
  const SavedScreen({super.key, this.initialCollectionId});

  /// The collection a link points at.
  final String? initialCollectionId;

  @override
  ConsumerState<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ConsumerState<SavedScreen> {
  late String? _collectionId = widget.initialCollectionId;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final collections = ref.watch(collectionsControllerProvider).value ?? [];

    final current = collections.where((c) => c.id == _collectionId).firstOrNull;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TabHeader(
          title: l10n.savedTitle,
          actions: [
            // Rename or delete the collection being looked at.
            if (current != null)
              ActionMenuButton<String>(
                key: const Key('collection-menu'),
                onSelected: (v) async {
                  if (v == 'edit') {
                    await editCollection(context, ref, current);
                  } else if (await deleteCollection(context, ref, current) &&
                      mounted) {
                    setState(() => _collectionId = null);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: MenuLabel(
                      AppIcons.pencilSimple,
                      l10n.collectionRename,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: MenuLabel(AppIcons.trash, l10n.collectionDelete),
                  ),
                ],
              ),
            IconButton(
              key: const Key('collection-new'),
              tooltip: l10n.collectionCreate,
              icon: const Icon(AppIcons.folderSimplePlus),
              onPressed: () => editCollection(context, ref),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          key: const Key('saved-search'),
          textInputAction: TextInputAction.search,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: l10n.savedSearchHint,
            prefixIcon: const Icon(AppIcons.magnifyingGlass),
          ),
        ),
        if (collections.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _chip(l10n.savedAll, null),
                for (final c in collections)
                  _chip('${c.name} (${c.placeCount})', c.id),
              ],
            ),
          ),
        ],
      ],
    );

    return SavedPlacesList(
      key: ValueKey(_collectionId),
      collectionId: _collectionId,
      query: _query,
      header: header,
    );
  }

  Widget _chip(String label, String? id) {
    final selected = _collectionId == id;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: AppChip(
        key: Key('saved-chip-${id ?? 'all'}'),
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _collectionId = id),
      ),
    );
  }
}
