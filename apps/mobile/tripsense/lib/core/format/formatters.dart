import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

String _locale(BuildContext context) =>
    Localizations.localeOf(context).toLanguageTag();

/// "15 Nov 2026" / "15 thg 11, 2026".
String formatDate(BuildContext context, DateTime date) =>
    DateFormat.yMMMd(_locale(context)).format(date);

String formatShortDate(BuildContext context, DateTime date) =>
    DateFormat.MMMd(_locale(context)).format(date);

String formatWeekday(BuildContext context, DateTime date) =>
    DateFormat.E(_locale(context)).format(date);

String formatMonthYear(BuildContext context, DateTime date) =>
    DateFormat.yMMMM(_locale(context)).format(date);

String formatDateRange(BuildContext context, DateTime start, DateTime end) =>
    '${formatShortDate(context, start)} – ${formatDate(context, end)}';

/// "1.500.000 ₫" (vi) / "₫1,500,000" (en).
String formatVnd(BuildContext context, num amount) => NumberFormat.currency(
  locale: _locale(context),
  symbol: '₫',
  decimalDigits: 0,
).format(amount);

/// "just now", "5 min ago" style label for a past instant.
String formatRelative(BuildContext context, DateTime moment) {
  final isVi = Localizations.localeOf(context).languageCode == 'vi';
  final diff = DateTime.now().difference(moment);
  if (diff.inMinutes < 1) return isVi ? 'Vừa xong' : 'Just now';
  if (diff.inMinutes < 60) {
    return isVi ? '${diff.inMinutes} phút trước' : '${diff.inMinutes}m ago';
  }
  if (diff.inHours < 24) {
    return isVi ? '${diff.inHours} giờ trước' : '${diff.inHours}h ago';
  }
  if (diff.inDays < 7) {
    return isVi ? '${diff.inDays} ngày trước' : '${diff.inDays}d ago';
  }
  return formatDate(context, moment);
}

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
