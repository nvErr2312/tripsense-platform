import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/design/app_tokens.dart';
import '../../../l10n/gen/app_localizations.dart';

/// Round avatar: the photo when there is one, otherwise the name's initial.
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({
    super.key,
    required this.name,
    this.url,
    this.size = 48,
    this.online = false,
  });

  final String name;
  final String? url;
  final double size;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().characters.first.toUpperCase();
    final avatar = CircleAvatar(
      radius: size / 2,
      backgroundColor: AppTone.of(name).soft(context),
      foregroundImage: (url != null && url!.startsWith('https://'))
          ? NetworkImage(url!)
          : null,
      child: Text(
        initial,
        style: theme.textTheme.titleMedium?.copyWith(
          color: AppTone.of(name).strong(context),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    if (!online) return avatar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            width: size * 0.28,
            height: size * 0.28,
            decoration: BoxDecoration(
              color: colors.emerald,
              shape: BoxShape.circle,
              border: Border.all(color: colors.background, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}

/// "14:05" today, "Yesterday", weekday this week, otherwise "24/12".
String formatChatTime(BuildContext context, DateTime time, {DateTime? now}) {
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context).toString();
  final today = now ?? DateTime.now();
  final day = DateTime(time.year, time.month, time.day);
  final todayDay = DateTime(today.year, today.month, today.day);
  final diff = todayDay.difference(day).inDays;
  if (diff == 0) return DateFormat.Hm(locale).format(time);
  if (diff == 1) return l10n.chatYesterday;
  if (diff > 1 && diff < 7) return DateFormat.E(locale).format(time);
  return DateFormat.Md(locale).format(time);
}
