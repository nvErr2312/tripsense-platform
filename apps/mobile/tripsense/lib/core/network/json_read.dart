/// Tolerant JSON readers shared by every repository. They never throw on
/// unexpected shapes so a single odd field cannot break a whole screen.
library;

Map<String, dynamic>? readMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

List<Map<String, dynamic>> readMaps(Object? value) => value is List
    ? [
        for (final item in value)
          if (item is Map) Map<String, dynamic>.from(item),
      ]
    : const [];

/// Non-blank string or null.
String? readText(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

String readString(Object? value, [String fallback = '']) =>
    readText(value) ?? fallback;

int? readInt(Object? value) => value is num ? value.toInt() : null;

double? readDouble(Object? value) => value is num ? value.toDouble() : null;

bool readBool(Object? value, {bool fallback = false}) =>
    value is bool ? value : fallback;

DateTime? readDate(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

List<String> readStrings(Object? value) => value is List
    ? [
        for (final item in value)
          if (item != null) item.toString(),
      ]
    : const [];

/// `yyyy-MM-dd` for date-only API fields.
String formatApiDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Drops null values so optional fields are omitted from request bodies.
Map<String, dynamic> compact(Map<String, dynamic> body) => {
  for (final entry in body.entries)
    if (entry.value != null) entry.key: entry.value,
};
