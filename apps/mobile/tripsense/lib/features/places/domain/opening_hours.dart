/// Vietnamese weekday labels used by place-service, Monday first.
const _weekdayLabels = [
  'Thứ Hai',
  'Thứ Ba',
  'Thứ Tư',
  'Thứ Năm',
  'Thứ Sáu',
  'Thứ Bảy',
  'Chủ Nhật',
];

/// OpenStreetMap day codes, Monday first.
const _osmDays = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];

final _osmLine = RegExp(
  r'^((?:Mo|Tu|We|Th|Fr|Sa|Su)(?:\s*[-,]\s*(?:Mo|Tu|We|Th|Fr|Sa|Su))*)\s+(\d.*)$',
);

/// One line of the weekly schedule. [weekdays] holds 1 (Monday) to 7.
class OpeningDay {
  const OpeningDay(this.day, this.hours, [this.weekdays = const {}]);

  final String day;
  final String hours;
  final Set<int> weekdays;
}

/// Parses either "Thứ Hai: 07:00–22:00; Thứ Ba: ..." or the OpenStreetMap
/// form "Mo-Fr 08:00-17:00; Sa 08:00-12:00" into rows (empty on no match).
List<OpeningDay> parseOpeningHours(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  final text = raw.trim();
  if (text == '24/7') return const [OpeningDay('Hằng ngày', '24/7', _all)];
  final days = <OpeningDay>[];
  for (final part in text.split(';')) {
    final line = part.trim();
    final osm = _osmLine.firstMatch(line);
    if (osm != null) {
      final weekdays = _expand(osm.group(1)!);
      days.add(
        OpeningDay(
          _label(osm.group(1)!, weekdays),
          osm
              .group(2)!
              .replaceAll(RegExp(r'\s*,\s*'), ', ')
              .replaceAll('-', '–'),
          weekdays,
        ),
      );
      continue;
    }
    final index = line.indexOf(':');
    if (index <= 0) continue;
    final day = line.substring(0, index).trim();
    final hours = line.substring(index + 1).trim();
    // "07:30-11:30" has a colon too; a day name never holds a digit.
    if (day.isEmpty || hours.isEmpty || day.contains(RegExp(r'\d'))) continue;
    final at = _weekdayLabels.indexWhere(
      (l) => l.toLowerCase() == day.toLowerCase(),
    );
    days.add(OpeningDay(day, hours, at < 0 ? const {} : {at + 1}));
  }
  return days;
}

/// Hours for [now]'s weekday, or null when the text has no entry for it.
String? todayOpeningHours(String? raw, DateTime now) {
  for (final day in parseOpeningHours(raw)) {
    if (day.weekdays.contains(now.weekday)) return day.hours;
  }
  return null;
}

const _all = {1, 2, 3, 4, 5, 6, 7};

Set<int> _expand(String spec) {
  final result = <int>{};
  for (final piece in spec.split(',')) {
    final ends = piece.split('-').map((s) => _osmDays.indexOf(s.trim()) + 1);
    final from = ends.first;
    final to = ends.last;
    if (from <= 0 || to <= 0) continue;
    // "Fr-Mo" wraps past Sunday.
    for (var d = from; ; d = d % 7 + 1) {
      result.add(d);
      if (d == to) break;
    }
  }
  return result;
}

String _label(String spec, Set<int> weekdays) {
  if (weekdays.length == 7) return 'Hằng ngày';
  return spec
      .split(',')
      .map(
        (piece) => piece
            .split('-')
            .map((s) => _weekdayLabels[_osmDays.indexOf(s.trim())])
            .join(' – '),
      )
      .join(', ');
}
