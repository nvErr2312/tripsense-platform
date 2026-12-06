/// Finding the meeting point by address (place-service `/api/places/address`, MapVina behind it).
library;

const minAddressChars = 3;
const maxAddressChars = 120;
const maxFlagLabel = 60;

/// How long typing must pause before a search is sent.
const addressDebounce = Duration(milliseconds: 350);

/// One result while typing; resolve it to get its coordinates.
class AddressSuggestion {
  const AddressSuggestion({
    required this.placeId,
    required this.title,
    required this.address,
  });

  final String placeId;

  /// The house number and street, or the name of the place.
  final String title;

  /// The full address, as shown under the title.
  final String address;
}

class ResolvedAddress extends AddressSuggestion {
  const ResolvedAddress({
    required super.placeId,
    required super.title,
    required super.address,
    required this.lat,
    required this.lng,
  });

  final double lat;
  final double lng;
}

abstract interface class AddressSearchRepository {
  /// At most six suggestions; [near] puts closer places first.
  Future<List<AddressSuggestion>> suggest(
    String query, {
    ({double lat, double lng})? near,
  });

  Future<ResolvedAddress> resolve(String placeId);
}

final _controlChars = RegExp(r'[\u0000-\u001f\u007f]');
final _spaces = RegExp(r'\s+');

/// Control characters out, runs of spaces squeezed, ends trimmed.
String cleanAddressQuery(String raw) =>
    raw.replaceAll(_controlChars, ' ').replaceAll(_spaces, ' ').trim();

/// Enough to search for: at least three characters that are not spaces.
bool isSearchable(String raw) {
  final text = cleanAddressQuery(raw);
  return text.replaceAll(' ', '').length >= minAddressChars &&
      text.length <= maxAddressChars;
}

/// The flag's name taken from an address, cut to the length the server allows.
String flagLabelFrom(String title) {
  final text = cleanAddressQuery(title);
  return text.length <= maxFlagLabel
      ? text
      : text.substring(0, maxFlagLabel).trim();
}
