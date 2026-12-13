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
import '../domain/collections.dart';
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

    // Loading, error and empty keep the header and centre in what is left.
    Widget state(Widget child) => RefreshIndicator(
      onRefresh: notifier.refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.sm,
                AppSpacing.page,
                0,
              ),
              sliver: SliverToBoxAdapter(child: header),
            ),
          ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: SafeArea(top: false, child: child),
          ),
        ],
      ),
    );

    return saved.when(
      loading: () => state(const LoadingView()),
      error: (e, _) => state(ErrorView(error: e, onRetry: notifier.refresh)),
      data: (list) {
        final items = filterSaved(list.items, query);
        if (items.isEmpty) {
          final searching = list.items.isNotEmpty;
          final title = collectionId == null
              ? l10n.savedEmptyTitle
              : l10n.savedCollectionEmptyTitle;
          final hint = collectionId == null
              ? l10n.savedEmptyHint
              : l10n.savedCollectionEmptyHint;
          return state(
            EmptyView(
              icon: AppIcons.bookmarkSimple,
              message: searching ? l10n.savedSearchEmpty : '$title\n$hint',
              actionLabel: searching ? null : l10n.savedExploreAction,
              onAction: searching ? null : () => context.go(Routes.explore),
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
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final collections = ref.watch(collectionsControllerProvider).value ?? [];

    final current = collections.where((c) => c.id == _collectionId).firstOrNull;

    final query = _search.text;
    // Nothing to search until the list has something in it.
    final searchable =
        query.isNotEmpty ||
        (ref
                .watch(savedPlacesProvider(_collectionId))
                .value
                ?.items
                .isNotEmpty ??
            false);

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
          ],
        ),
        if (searchable) ...[
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const Key('saved-search'),
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: l10n.savedSearchHint,
              prefixIcon: const Icon(AppIcons.magnifyingGlass),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _chip(Text(l10n.savedAll), null),
              for (final c in collections) _chip(_collectionLabel(c), c.id),
              AppChip(
                key: const Key('collection-new'),
                avatar: const Icon(AppIcons.plus),
                label: Text(l10n.collectionCreate),
                onSelected: (_) async {
                  final created = await editCollection(context, ref);
                  if (created != null && mounted) {
                    setState(() => _collectionId = created.id);
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );

    return SavedPlacesList(
      key: ValueKey(_collectionId),
      collectionId: _collectionId,
      query: query,
      header: header,
    );
  }

  /// Name, cut when long, then how many places it holds.
  Widget _collectionLabel(PlaceCollection collection) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 180),
        child: Text(
          collection.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      const SizedBox(width: 6),
      Opacity(opacity: 0.6, child: Text('${collection.placeCount}')),
    ],
  );

  Widget _chip(Widget label, String? id) {
    final selected = _collectionId == id;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: AppChip(
        key: Key('saved-chip-${id ?? 'all'}'),
        label: label,
        selected: selected,
        onSelected: (_) => setState(() => _collectionId = id),
      ),
    );
  }
}
