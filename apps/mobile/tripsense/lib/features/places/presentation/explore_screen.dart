import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../core/ui/state_views.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../collections/presentation/widgets/save_button.dart';
import '../../map/presentation/places_map.dart';
import '../domain/destinations.dart';
import '../domain/place.dart';
import 'explore_controller.dart';
import 'widgets/place_card.dart';

String _tabLabel(AppLocalizations l10n, ExploreTab tab) => switch (tab) {
  ExploreTab.forYou => l10n.exploreTabForYou,
  ExploreTab.food => l10n.exploreTabFood,
  ExploreTab.cafes => l10n.exploreTabCafes,
  ExploreTab.stays => l10n.exploreTabStays,
  ExploreTab.attractions => l10n.exploreTabAttractions,
};

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _mapMode = false;
  final _headerKey = GlobalKey();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit(String text) {
    _focus.unfocus();
    ref.read(autocompleteControllerProvider.notifier).clear();
    ref.read(exploreControllerProvider.notifier).search(text);
  }

  void _clear() {
    _controller.clear();
    ref.read(autocompleteControllerProvider.notifier).clear();
    ref.read(exploreControllerProvider.notifier).clearSearch();
  }

  Future<void> _pickDestination() async {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(exploreControllerProvider.notifier);
    final current = ref.read(exploreControllerProvider).destination;
    final picked = await showModalBottomSheet<DestinationPreset>(
      useRootNavigator: true,
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                l10n.exploreChooseDestination,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final d in destinationPresets)
              ListTile(
                key: Key('destination-${d.id}'),
                title: Text(d.name),
                trailing: d.id == current.id ? const Icon(Icons.check) : null,
                onTap: () => Navigator.of(context).pop(d),
              ),
          ],
        ),
      ),
    );
    if (picked != null) controller.selectDestination(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(exploreControllerProvider);
    final suggestions = ref.watch(autocompleteControllerProvider).value ?? [];
    final showSuggestions = _focus.hasFocus && suggestions.isNotEmpty;

    final header = KeyedSubtree(
      key: _headerKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.sm,
              AppSpacing.page,
              AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ActionChip(
                      key: const Key('destination-pill'),
                      avatar: const Icon(Icons.place_outlined, size: 18),
                      label: Text(state.destination.name),
                      onPressed: _pickDestination,
                    ),
                    const Spacer(),
                    ActionChip(
                      key: const Key('map-toggle'),
                      avatar: Icon(
                        _mapMode
                            ? Icons.view_list_outlined
                            : Icons.map_outlined,
                        size: 18,
                      ),
                      label: Text(
                        _mapMode ? l10n.exploreShowList : l10n.exploreShowMap,
                      ),
                      onPressed: () => setState(() => _mapMode = !_mapMode),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  key: const Key('explore-search'),
                  controller: _controller,
                  focusNode: _focus,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) {
                    setState(() {});
                    ref
                        .read(autocompleteControllerProvider.notifier)
                        .onQueryChanged(value, state.destination);
                  },
                  onSubmitted: _submit,
                  decoration: InputDecoration(
                    hintText: l10n.exploreSearchHint,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _controller.text.isEmpty
                        ? null
                        : IconButton(
                            key: const Key('explore-clear'),
                            tooltip: l10n.exploreClearSearch,
                            icon: const Icon(Icons.close),
                            onPressed: _clear,
                          ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              itemCount: ExploreTab.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, i) {
                final tab = ExploreTab.values[i];
                final selected = tab == state.tab;
                return ChoiceChip(
                  key: Key('tab-${tab.name}'),
                  label: Text(_tabLabel(l10n, tab)),
                  showCheckmark: false,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? context.colors.primaryForeground
                        : context.colors.foreground,
                  ),
                  selected: selected,
                  onSelected: (_) {
                    _controller.clear();
                    ref.read(exploreControllerProvider.notifier).selectTab(tab);
                  },
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );

    // Map and suggestions need a fixed header; the feed scrolls it away so the
    // photos get the whole screen.
    if (showSuggestions || _mapMode) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Expanded(
            child: showSuggestions
                ? _Suggestions(
                    suggestions: suggestions,
                    onPick: (s) {
                      _controller.text = s.title;
                      _submit(s.title);
                    },
                  )
                : _MapResults(state: state),
          ),
        ],
      );
    }
    return _Results(state: state, header: header);
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.suggestions, required this.onPick});

  final List<PlaceSuggestion> suggestions;
  final ValueChanged<PlaceSuggestion> onPick;

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      for (final s in suggestions)
        ListTile(
          leading: const Icon(Icons.search),
          title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: s.subtitle == null
              ? null
              : Text(s.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => onPick(s),
        ),
    ],
  );
}

class _Results extends ConsumerWidget {
  const _Results({required this.state, required this.header});

  final ExploreState state;
  final Widget header;

  Widget _fixed(Widget body) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      header,
      Expanded(child: body),
    ],
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(exploreControllerProvider.notifier);

    return state.places.when(
      loading: () => _fixed(const _Skeleton()),
      error: (error, _) =>
          _fixed(ErrorView(error: error, onRetry: controller.refresh)),
      data: (places) {
        if (places.isEmpty) {
          return _fixed(
            EmptyView(
              icon: Icons.search_off,
              message: '${l10n.exploreEmptyTitle}\n${l10n.exploreEmptyHint}',
            ),
          );
        }
        final note = state.isSearching
            ? l10n.exploreSearchResults(state.query)
            : (state.usedFallback ? l10n.exploreFallbackNote : null);
        return RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView.builder(
            key: const Key('explore-list'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: AppSpacing.page),
            itemCount: places.length + (note == null ? 1 : 2) + 1,
            itemBuilder: (context, i) {
              if (i == 0) return header;
              if (note != null && i == 1) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    0,
                    AppSpacing.page,
                    AppSpacing.md,
                  ),
                  child: Text(
                    note,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.colors.mutedForeground,
                    ),
                  ),
                );
              }
              final offset = note == null ? 1 : 2;
              if (i == places.length + offset) {
                return _LoadMoreFooter(
                  visible: state.canLoadMore,
                  loading: state.loadingMore,
                  onPressed: controller.loadMore,
                );
              }
              final place = places[i - offset];
              return Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  0,
                  AppSpacing.page,
                  AppSpacing.lg,
                ),
                child: PlaceCard(
                  place: place,
                  trailing: SaveButton(place: place),
                  onTap: () =>
                      context.push(Routes.place(place.id), extra: place),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// "Load more" button; also fires when the user scrolls to it.
class _LoadMoreFooter extends StatefulWidget {
  const _LoadMoreFooter({
    required this.visible,
    required this.loading,
    required this.onPressed,
  });

  final bool visible;
  final bool loading;
  final VoidCallback onPressed;

  @override
  State<_LoadMoreFooter> createState() => _LoadMoreFooterState();
}

class _LoadMoreFooterState extends State<_LoadMoreFooter> {
  @override
  void initState() {
    super.initState();
    // Reaching the footer (lazy list) means the user scrolled to the end.
    if (widget.visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.visible && !widget.loading) widget.onPressed();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible && !widget.loading) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.page),
      child: Center(
        child: widget.loading
            ? const SizedBox.square(
                dimension: 28,
                child: CircularProgressIndicator(strokeWidth: 3),
              )
            : OutlinedButton(
                key: const Key('explore-load-more'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: widget.onPressed,
                child: Text(AppLocalizations.of(context).exploreLoadMore),
              ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListView.separated(
      key: const Key('explore-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.page),
      itemCount: 3,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.lg),
      itemBuilder: (_, _) => Container(
        height: 240,
        decoration: BoxDecoration(
          color: colors.muted,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
      ),
    );
  }
}

/// Current results as pins; tapping a pin shows a compact card over the map.
class _MapResults extends ConsumerStatefulWidget {
  const _MapResults({required this.state});

  final ExploreState state;

  @override
  ConsumerState<_MapResults> createState() => _MapResultsState();
}

class _MapResultsState extends ConsumerState<_MapResults> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final controller = ref.read(exploreControllerProvider.notifier);

    return state.places.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(error: error, onRetry: controller.refresh),
      data: (places) {
        final located = [
          for (final p in places)
            if (p.location != null) p,
        ];
        Place? selected;
        for (final p in located) {
          if (p.id == _selectedId) selected = p;
        }
        final dest = state.destination;
        return Stack(
          children: [
            Positioned.fill(
              child: ref.watch(placesMapBuilderProvider)(
                context,
                PlacesMapData(
                  markers: [
                    for (final p in located)
                      MapMarker(id: p.id, point: p.location!),
                  ],
                  center: GeoPoint(dest.lat, dest.lng),
                  selectedId: selected?.id,
                  onSelect: (id) => setState(() => _selectedId = id),
                ),
              ),
            ),
            if (selected != null)
              Positioned(
                left: AppSpacing.page,
                right: AppSpacing.page,
                bottom: AppSpacing.page,
                child: PlaceMiniCard(
                  key: const Key('map-selected-card'),
                  place: selected,
                  trailing: SaveButton(place: selected),
                  onTap: () =>
                      context.push(Routes.place(selected!.id), extra: selected),
                ),
              ),
          ],
        );
      },
    );
  }
}
