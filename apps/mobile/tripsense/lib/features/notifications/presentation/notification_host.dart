import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_router.dart';
import '../../../app/design/app_tokens.dart';
import '../../../app/routes.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../chat/presentation/chat_controller.dart';
import '../../collections/presentation/collections_controller.dart';
import '../../trips/presentation/trips_controller.dart';
import '../data/notification_events.dart';
import '../data/push_registrar.dart';
import '../domain/notifications.dart';
import 'notification_presenter.dart';
import 'notifications_controller.dart';

/// Sits above the router. While someone is signed in and the app is on screen
/// it listens for new notifications and shows them as a banner.
class NotificationHost extends ConsumerStatefulWidget {
  const NotificationHost({super.key, required this.child});

  final Widget child;

  static const bannerDuration = Duration(seconds: 4);

  @override
  ConsumerState<NotificationHost> createState() => _NotificationHostState();
}

class _NotificationHostState extends ConsumerState<NotificationHost> {
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<NotificationEvent>? _events;
  Timer? _hideTimer;
  AppNotification? _banner;
  String? _userId;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _foreground = false;
        _disconnect();
        _dismiss();
      },
      onShow: () {
        _foreground = true;
        if (_userId != null) {
          _connect();
          _reconcile();
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _disconnect();
    _hideTimer?.cancel();
    super.dispose();
  }

  void _userChanged(String? userId) {
    if (userId == _userId) return;
    _userId = userId;
    _disconnect();
    _dismiss();
    if (userId == null) return;
    if (_foreground) _connect();
    unawaited(
      ref
          .read(pushRegistrarProvider)
          .register(
            locale: Localizations.localeOf(context).languageCode,
            onOpen: _openFromPush,
          ),
    );
  }

  void _connect() {
    _events ??= ref.read(notificationStreamProvider)(_reconcile).listen(_onEvent);
  }

  void _disconnect() {
    unawaited(_events?.cancel());
    _events = null;
  }

  void _reconcile() {
    if (!mounted || _userId == null) return;
    ref.invalidate(chatUnreadProvider);
    if (ref.exists(notificationsControllerProvider)) {
      unawaited(
        ref.read(notificationsControllerProvider.notifier).reloadQuietly(),
      );
    }
  }

  void _onEvent(NotificationEvent event) {
    if (!mounted) return;
    _reconcile();
    final n = event.notification;
    if (n.eventType == 'TRIP_INVITED') ref.invalidate(pendingInvitationsProvider);
    if (event.silent || _isOnScreen(n)) return;
    setState(() => _banner = n);
    _hideTimer?.cancel();
    _hideTimer = Timer(NotificationHost.bannerDuration, _dismiss);
  }

  /// A message for the conversation that is already open needs no banner.
  bool _isOnScreen(AppNotification n) {
    final id = n.targetId;
    if (n.targetKind != 'CONVERSATION' || id == null) return false;
    final router = ref.read(appRouterProvider);
    return router.state.uri.path == Routes.chatThread(id);
  }

  void _dismiss() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (_banner != null && mounted) setState(() => _banner = null);
  }

  void _open(AppNotification n) {
    _dismiss();
    if (n.id.isNotEmpty && n.category != 'MESSAGES') {
      unawaited(_markRead(n));
    }
    ref.read(appRouterProvider).push(locationOf(n));
  }

  Future<void> _markRead(AppNotification n) async {
    // Booking and invitation events are not stored in the inbox.
    if (n.eventType == 'BOOKING_UPDATED' || n.eventType == 'TRIP_INVITED') {
      return;
    }
    await ref.read(notificationsControllerProvider.notifier).markRead(n);
  }

  void _openFromPush(Map<String, dynamic> data) {
    if (!mounted || _userId == null) return;
    String? text(String key) => data[key] is String ? data[key] as String : null;
    ref
        .read(appRouterProvider)
        .push(
          notificationLocation(
            type: text('type'),
            targetKind: text('targetKind'),
            targetId: text('targetId'),
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(signedInUserIdProvider);
    if (userId != _userId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _userChanged(ref.read(signedInUserIdProvider));
      });
    }
    final banner = _banner;
    return Stack(
      children: [
        widget.child,
        if (banner != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: InAppBanner(
              key: ValueKey(banner.id),
              notification: banner,
              onTap: () => _open(banner),
              onDismiss: _dismiss,
            ),
          ),
      ],
    );
  }
}

/// The card that drops from the top edge. Tap opens it, swipe up removes it.
class InAppBanner extends StatelessWidget {
  const InAppBanner({
    super.key,
    required this.notification,
    required this.onTap,
    required this.onDismiss,
  });

  final AppNotification notification;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final n = notification;
    final isMessage = n.category == 'MESSAGES';
    final preview = n.params['preview'];
    final title = isMessage
        ? (n.actorName ?? l10n.notifFilterChat)
        : activityText(l10n, n);
    final body = isMessage ? (preview ?? l10n.notifNewMessage) : preview;
    final avatar = n.actorAvatarUrl;
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    final card = Material(
      color: colors.card,
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('in-app-banner'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, 10, 4, 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: colors.brandSoft,
                foregroundImage: avatar != null && avatar.startsWith('https://')
                    ? NetworkImage(avatar)
                    : null,
                onForegroundImageError:
                    avatar != null && avatar.startsWith('https://')
                    ? (_, _) {}
                    : null,
                child: Icon(activityIcon(n), size: 20, color: colors.brandText),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: colors.foreground,
                        ),
                      ),
                      if (body != null && body.isNotEmpty)
                        Text(
                          body,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.mutedForeground,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              // No tooltip: the banner lives above the Navigator's Overlay.
              Semantics(
                button: true,
                label: l10n.notifBannerDismiss,
                child: InkResponse(
                  key: const Key('in-app-banner-dismiss'),
                  onTap: onDismiss,
                  radius: 24,
                  child: SizedBox.square(
                    dimension: 44,
                    child: Icon(
                      Icons.close,
                      size: 20,
                      color: colors.mutedForeground,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final body_ = SafeArea(
      bottom: false,
      minimum: const EdgeInsets.only(top: AppSpacing.sm),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: GestureDetector(
              onVerticalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0) < 0) onDismiss();
              },
              child: card,
            ),
          ),
        ),
      ),
    );
    if (reduceMotion) return body_;
    // The slide tells the eye where the card came from; nothing else moves.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: -1, end: 0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (_, value, child) =>
          FractionalTranslation(translation: Offset(0, value), child: child),
      child: body_,
    );
  }
}
