import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/address_search_repository_impl.dart';
import '../domain/address_search.dart';

enum AddressStatus { idle, tooShort, loading, ready, empty, failed }

class AddressSearchState {
  const AddressSearchState({
    this.status = AddressStatus.idle,
    this.results = const [],
    this.resolving = false,
    this.resolveFailed = false,
  });

  final AddressStatus status;
  final List<AddressSuggestion> results;

  /// The coordinates of a chosen suggestion are being looked up.
  final bool resolving;
  final bool resolveFailed;

  AddressSearchState copyWith({
    AddressStatus? status,
    List<AddressSuggestion>? results,
    bool? resolving,
    bool? resolveFailed,
  }) => AddressSearchState(
    status: status ?? this.status,
    results: results ?? this.results,
    resolving: resolving ?? this.resolving,
    resolveFailed: resolveFailed ?? this.resolveFailed,
  );
}

/// Suggestions for what is being typed. Nothing is asked for fewer than three characters and only
/// after typing pauses, so each search costs one call rather than one per key. A late answer to an
/// older text is dropped. A failure only changes the status: it never carries what the server said.
class AddressSearchController extends Notifier<AddressSearchState> {
  Timer? _timer;
  int _generation = 0;

  @override
  AddressSearchState build() {
    ref.onDispose(() => _timer?.cancel());
    return const AddressSearchState();
  }

  AddressSearchRepository get _repo =>
      ref.read(addressSearchRepositoryProvider);

  void onChanged(String raw, {({double lat, double lng})? near}) {
    _timer?.cancel();
    final generation = ++_generation;
    final text = cleanAddressQuery(raw);
    if (text.isEmpty) {
      state = const AddressSearchState();
      return;
    }
    if (!isSearchable(text)) {
      state = const AddressSearchState(status: AddressStatus.tooShort);
      return;
    }
    state = state.copyWith(status: AddressStatus.loading, resolveFailed: false);
    _timer = Timer(addressDebounce, () => _search(text, near, generation));
  }

  Future<void> _search(
    String text,
    ({double lat, double lng})? near,
    int generation,
  ) async {
    try {
      final results = await _repo.suggest(text, near: near);
      if (!ref.mounted || generation != _generation) return;
      state = AddressSearchState(
        status: results.isEmpty ? AddressStatus.empty : AddressStatus.ready,
        results: results,
      );
    } on Object {
      if (!ref.mounted || generation != _generation) return;
      state = const AddressSearchState(status: AddressStatus.failed);
    }
  }

  /// The exact point of a suggestion, or null when it could not be looked up.
  Future<ResolvedAddress?> choose(AddressSuggestion suggestion) async {
    _timer?.cancel();
    final generation = ++_generation;
    state = state.copyWith(resolving: true, resolveFailed: false);
    try {
      final address = await _repo.resolve(suggestion.placeId);
      if (!ref.mounted || generation != _generation) return null;
      state = const AddressSearchState();
      return address;
    } on Object {
      if (ref.mounted && generation == _generation) {
        state = state.copyWith(resolving: false, resolveFailed: true);
      }
      return null;
    }
  }

  void clear() {
    _timer?.cancel();
    _generation++;
    state = const AddressSearchState();
  }
}

final addressSearchControllerProvider =
    NotifierProvider.autoDispose<AddressSearchController, AddressSearchState>(
      AddressSearchController.new,
    );
