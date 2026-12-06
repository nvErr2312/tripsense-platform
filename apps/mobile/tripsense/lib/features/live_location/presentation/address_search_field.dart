import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/app_tokens.dart';
import '../../../core/ui/app_icons.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../domain/address_search.dart';
import 'address_search_controller.dart';

/// A box to find the meeting point by house number and street, or by the name of a place. Choosing a
/// result looks up its exact coordinates. It only ever shows plain messages: a failed search never
/// shows what the server said, and tapping the map still works.
class AddressSearchField extends ConsumerStatefulWidget {
  const AddressSearchField({super.key, required this.onSelected, this.near});

  final ValueChanged<ResolvedAddress> onSelected;

  /// Results nearer to this point come first (your own position, when you share it).
  final ({double lat, double lng})? near;

  @override
  ConsumerState<AddressSearchField> createState() => _AddressSearchFieldState();
}

class _AddressSearchFieldState extends ConsumerState<AddressSearchField> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  AddressSearchController get _controller =>
      ref.read(addressSearchControllerProvider.notifier);

  Future<void> _choose(AddressSuggestion suggestion) async {
    final address = await _controller.choose(suggestion);
    if (address == null || !mounted) return;
    setState(() => _text.text = address.title);
    widget.onSelected(address);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final state = ref.watch(addressSearchControllerProvider);

    Widget? suffix;
    if (state.resolving) {
      suffix = const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    } else if (_text.text.isNotEmpty) {
      suffix = IconButton(
        key: const Key('live-address-clear'),
        tooltip: l10n.liveSearchClear,
        icon: const Icon(AppIcons.x, size: 18),
        onPressed: () {
          _controller.clear();
          setState(_text.clear);
        },
      );
    }

    Widget message(String text, {Key? key}) => Padding(
      key: key,
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.mutedForeground,
        ),
      ),
    );

    Widget panel() {
      if (_text.text.trim().isEmpty) return const SizedBox.shrink();
      if (state.resolveFailed) {
        return message(
          l10n.liveSearchResolveError,
          key: const Key('live-address-message'),
        );
      }
      return switch (state.status) {
        AddressStatus.idle => const SizedBox.shrink(),
        AddressStatus.tooShort => message(
          l10n.liveSearchHint,
          key: const Key('live-address-message'),
        ),
        AddressStatus.loading => message(
          l10n.liveSearchLoading,
          key: const Key('live-address-message'),
        ),
        AddressStatus.empty => message(
          l10n.liveSearchEmpty,
          key: const Key('live-address-message'),
        ),
        AddressStatus.failed => message(
          l10n.liveSearchError,
          key: const Key('live-address-message'),
        ),
        AddressStatus.ready => Container(
          key: const Key('live-address-results'),
          margin: const EdgeInsets.only(top: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: theme.dividerColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < state.results.length; i++) ...[
                if (i > 0) Divider(height: 1, color: theme.dividerColor),
                InkWell(
                  key: Key('live-address-result-$i'),
                  onTap: state.resolving
                      ? null
                      : () => _choose(state.results[i]),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 10,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(AppIcons.mapPin, size: 18, color: colors.primary),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                state.results[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                state.results[i].address,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.mutedForeground,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      };
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.liveSearchLabel, style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        TextField(
          key: const Key('live-address-field'),
          controller: _text,
          maxLength: maxAddressChars,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: l10n.liveSearchPlaceholder,
            counterText: '',
            prefixIcon: const Icon(AppIcons.magnifyingGlass, size: 20),
            suffixIcon: suffix,
          ),
          onChanged: (value) {
            setState(() {});
            _controller.onChanged(value, near: widget.near);
          },
        ),
        panel(),
      ],
    );
  }
}
