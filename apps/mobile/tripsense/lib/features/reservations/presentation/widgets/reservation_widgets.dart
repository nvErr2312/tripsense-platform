import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/design/app_tokens.dart';
import '../../../../core/ui/app_card.dart';
import '../../../../core/ui/app_chip.dart';
import '../../../../core/ui/app_icons.dart';
import '../../../../core/ui/color_tiles.dart';
import '../../../../core/ui/snack.dart';
import '../../../../l10n/gen/app_localizations.dart';
import '../../data/reservations_repository_impl.dart';
import '../reservations_controllers.dart';

/// Card used by every reservation list.
class ReservationCard extends StatelessWidget {
  const ReservationCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpacing.md),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: AppCard(onTap: onTap, padding: padding, child: child),
  );
}

/// A row in a browse list: flat, split from the next by a hairline, so long
/// lists read as lists and cards stay for bookings and details.
class ServiceTile extends StatelessWidget {
  const ServiceTile({super.key, required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.colors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: child,
      ),
    ),
  );
}

/// The facts of a browse row, with [leading] only when it says something the
/// text does not: who the person is, or what kind of gear it is.
class ServiceRow extends StatelessWidget {
  const ServiceRow({super.key, required this.children, this.leading});

  final Widget? leading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (leading != null) ...[leading!, const SizedBox(width: AppSpacing.md)],
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    ],
  );
}

/// The item's photo, or a flat tile with its kind's icon.
class ServiceThumb extends StatelessWidget {
  const ServiceThumb({super.key, required this.icon, this.imageUrl});

  final IconData icon;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final fallback = PlaceholderTile(icon, iconSize: 24);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.thumb),
      child: SizedBox.square(
        dimension: 72,
        child: imageUrl == null
            ? fallback
            : CachedNetworkImage(
                imageUrl: imageUrl!,
                fit: BoxFit.cover,
                memCacheWidth: 256,
                errorWidget: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

/// One booking: what it is and its status, then its details.
class BookingCard extends StatelessWidget {
  const BookingCard({
    super.key,
    required this.icon,
    required this.title,
    required this.status,
    required this.children,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String status;
  final VoidCallback? onTap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ReservationCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(icon, size: 40),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.colors.mutedForeground,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              StatusPill(status),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ...children,
        ],
      ),
    );
  }
}

/// The screen's main action, pinned above the home indicator.
class BottomAction extends StatelessWidget {
  const BottomAction({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.background,
      border: Border(top: BorderSide(color: context.colors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          AppSpacing.md + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: child,
      ),
    ),
  );
}

/// Start and end dates facing each other.
class DateSpan extends StatelessWidget {
  const DateSpan({
    super.key,
    required this.fromLabel,
    required this.from,
    required this.toLabel,
    required this.to,
  });

  final String fromLabel;
  final String from;
  final String toLabel;
  final String to;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    Widget side(String label, String value, CrossAxisAlignment align) =>
        Expanded(
          child: Column(
            crossAxisAlignment: align,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
              Text(value, style: theme.textTheme.titleSmall),
            ],
          ),
        );
    return Row(
      children: [
        side(fromLabel, from, CrossAxisAlignment.start),
        Icon(AppIcons.arrowRight, size: 18, color: colors.mutedForeground),
        side(toLabel, to, CrossAxisAlignment.end),
      ],
    );
  }
}

class PriceText extends StatelessWidget {
  const PriceText(this.value, {super.key});

  final String value;

  @override
  Widget build(BuildContext context) =>
      Text(value, style: Theme.of(context).textTheme.titleMedium);
}

class InfoLine extends StatelessWidget {
  const InfoLine(this.icon, this.text, {super.key});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: context.colors.mutedForeground),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

/// Server status code in the user's language; unknown codes stay readable.
String statusText(AppLocalizations l10n, String code) => switch (code) {
  'HELD' => l10n.statusHeld,
  'CONFIRMED' => l10n.statusConfirmed,
  'CANCELLED' => l10n.statusCancelled,
  'EXPIRED' => l10n.statusExpired,
  'CHECKED_IN' => l10n.statusCheckedIn,
  'CHECKED_OUT' => l10n.statusCheckedOut,
  'NO_SHOW' => l10n.statusNoShow,
  'PENDING' => l10n.statusPending,
  'ACCEPTED' => l10n.statusAccepted,
  'DECLINED' => l10n.statusDeclined,
  'REJECTED' => l10n.statusRejected,
  'PAID' => l10n.statusPaid,
  'COMPLETED' => l10n.statusCompleted,
  'WITHDRAWN' => l10n.statusWithdrawn,
  'IN_USE' => l10n.statusInUse,
  'RETURNED' => l10n.statusReturned,
  'OPEN' => l10n.statusOpen,
  'ASSIGNED' => l10n.statusAssigned,
  'RESOLVED' => l10n.statusResolved,
  _ => code.replaceAll('_', ' ').toLowerCase(),
};

/// Small pill showing a server status code ("CONFIRMED", "PENDING"...).
class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final good = const {
      'CONFIRMED',
      'ACCEPTED',
      'PAID',
      'CHECKED_OUT',
      'COMPLETED',
    }.contains(status);
    final bad = const {
      'CANCELLED',
      'EXPIRED',
      'DECLINED',
      'REJECTED',
      'NO_SHOW',
      'WITHDRAWN',
    }.contains(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: good
            ? colors.emeraldSoft
            : bad
            ? colors.secondary
            : colors.amberSoft,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        statusText(AppLocalizations.of(context), status),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: good
              ? colors.emerald
              : bad
              ? colors.mutedForeground
              : colors.amber,
        ),
      ),
    );
  }
}

/// Bottom sheet to describe a problem; creates a support case on submit.
Future<void> showSupportCaseSheet(
  BuildContext context, {
  required String resourceType,
  required String resourceId,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) =>
      _SupportCaseSheet(resourceType: resourceType, resourceId: resourceId),
);

class _SupportCaseSheet extends ConsumerStatefulWidget {
  const _SupportCaseSheet({
    required this.resourceType,
    required this.resourceId,
  });

  final String resourceType;
  final String resourceId;

  @override
  ConsumerState<_SupportCaseSheet> createState() => _SupportCaseSheetState();
}

class _SupportCaseSheetState extends ConsumerState<_SupportCaseSheet> {
  final _text = TextEditingController();
  String _category = 'PAYMENT_OR_REFUND';
  bool _invalid = false;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context);
    if (_text.text.trim().isEmpty) {
      setState(() => _invalid = true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(reservationsRepositoryProvider)
          .createSupportCase(
            resourceType: widget.resourceType,
            resourceId: widget.resourceId,
            category: _category,
            reason: _text.text,
          );
      ref.invalidate(supportCasesProvider);
      if (!mounted) return;
      Navigator.pop(context);
      showTextSnack(context, l10n.supportCaseSent);
    } on Object catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showFailureSnack(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final categories = {
      'PAYMENT_OR_REFUND': l10n.supportCaseCatPayment,
      'DATES_OR_GUESTS': l10n.supportCaseCatDates,
      'CHECK_IN_ISSUE': l10n.supportCaseCatCheckIn,
      'OTHER': l10n.supportCaseCatOther,
    };
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
        left: AppSpacing.page,
        right: AppSpacing.page,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.supportCaseNew,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final entry in categories.entries)
                  AppChip(
                    key: Key('case-${entry.key}'),
                    label: Text(entry.value),
                    selected: _category == entry.key,
                    onSelected: (_) => setState(() => _category = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              key: const Key('case-text'),
              controller: _text,
              minLines: 3,
              maxLines: 6,
              maxLength: 2000,
              decoration: InputDecoration(
                hintText: l10n.supportCaseHint,
                errorText: _invalid ? l10n.supportCaseRequired : null,
              ),
            ),
            FilledButton(
              key: const Key('case-send'),
              onPressed: _busy ? null : _send,
              child: Text(l10n.supportCaseSend),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }
}

/// Top of a restaurant or guide page: the full name (the app bar only carries
/// the kind of page, so long names are never cut), a soft orange tile in
/// place of the photo these listings do not have, and the key facts.
class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.icon,
    required this.title,
    this.children = const [],
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.brandSoft,
        borderRadius: BorderRadius.circular(AppRadius.hero),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.background,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: colors.brand, size: 28),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          if (children.isNotEmpty) const SizedBox(height: AppSpacing.sm),
          ...children,
        ],
      ),
    );
  }
}
