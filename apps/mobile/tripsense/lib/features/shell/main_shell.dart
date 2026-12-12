import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/design/app_tokens.dart';
import '../../app/routes.dart';
import '../../core/ui/app_icons.dart';
import '../../core/ui/brand.dart';
import '../../core/ui/page_header.dart';
import '../../l10n/gen/app_localizations.dart';
import '../auth/presentation/session_controller.dart';
import '../chat/presentation/chat_controller.dart';
import '../community/domain/community.dart';
import '../community/presentation/widgets/post_card.dart';
import '../notifications/presentation/notifications_controller.dart';
import 'push_drawer.dart';

/// The four tabs (Explore, trips, chat, profile) with a create button between
/// them. Everything else lives in the side panel behind the menu button.
class MainShell extends ConsumerWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final unreadChat = ref.watch(chatUnreadProvider).value?.messages ?? 0;
    final session = ref.watch(sessionControllerProvider);
    final user = session is SessionAuthenticated ? session.user : null;

    void go(int index) {
      HapticFeedback.selectionClick();
      navigationShell.goBranch(
        index,
        initialLocation: index == navigationShell.currentIndex,
      );
    }

    return _HideOnScroll(
      tab: navigationShell.currentIndex,
      builder: (context, navVisible) => PushDrawer(
        menu: const AppDrawer(),
        child: Scaffold(
          // Status icons follow the page; the Explore band sets light ones over
          // itself and paints under the status bar.
          body: AnnotatedRegion<SystemUiOverlayStyle>(
            value: Theme.of(context).brightness == Brightness.dark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            child: SafeArea(
              top: navigationShell.currentIndex != 0,
              bottom: false,
              child: Builder(
                builder: (context) => ShellScope(
                  leading: const MenuButton(),
                  child: navigationShell,
                ),
              ),
            ),
          ),
          bottomNavigationBar: _Collapse(
            visible: navVisible,
            child: _TabBar(
              current: navigationShell.currentIndex,
              onTap: go,
              onCreate: () => showCreateSheet(context),
              avatarUrl: user?.avatarUrl,
              initial: (user?.displayName ?? '?').characters.first
                  .toUpperCase(),
              items: [
                _TabItem(
                  'explore',
                  AppIcons.compass,
                  AppIcons.compassFill,
                  l10n.navExplore,
                ),
                _TabItem(
                  'trips',
                  AppIcons.suitcaseRolling,
                  AppIcons.suitcaseRollingFill,
                  l10n.navTrips,
                ),
                _TabItem(
                  'chat',
                  AppIcons.chatCircle,
                  AppIcons.chatCircleFill,
                  l10n.navChat,
                  badge: unreadChat,
                ),
                _TabItem('profile', null, null, l10n.navProfile),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Scrolling down a tab's content hands the room to the content: the tab bar
/// folds away. Scrolling up, or switching tab, brings it back.
class _HideOnScroll extends StatefulWidget {
  const _HideOnScroll({required this.tab, required this.builder});

  final int tab;
  final Widget Function(BuildContext context, bool navVisible) builder;

  @override
  State<_HideOnScroll> createState() => _HideOnScrollState();
}

class _HideOnScrollState extends State<_HideOnScroll> {
  bool _visible = true;

  @override
  void didUpdateWidget(_HideOnScroll old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) _visible = true;
  }

  bool _onScroll(ScrollUpdateNotification n) {
    final delta = n.scrollDelta ?? 0;
    if (n.metrics.axis != Axis.vertical || n.dragDetails == null) return false;
    bool visible = _visible;
    if (n.metrics.pixels < 80 || delta < -4) {
      visible = true;
    } else if (delta > 4) {
      visible = false;
    }
    if (visible != _visible) setState(() => _visible = visible);
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollUpdateNotification>(
        onNotification: _onScroll,
        child: widget.builder(context, _visible),
      );
}

/// Folds its child to zero height (from the top) so the body grows with it.
class _Collapse extends StatelessWidget {
  const _Collapse({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: visible ? 1 : 0),
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeOutCubic,
    builder: (context, factor, child) => ClipRect(
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: factor,
        child: child,
      ),
    ),
    child: child,
  );
}

class _TabItem {
  const _TabItem(
    this.id,
    this.icon,
    this.selectedIcon,
    this.label, {
    this.badge = 0,
  });

  final String id;

  /// Null for the profile tab, which shows the traveler's avatar.
  final IconData? icon;
  final IconData? selectedIcon;
  final String label;
  final int badge;
}

/// Floating pill of icons, create button in the middle. Labels are read to
/// screen readers and shown on long press.
class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.items,
    required this.current,
    required this.onTap,
    required this.onCreate,
    required this.avatarUrl,
    required this.initial,
  });

  final List<_TabItem> items;
  final int current;
  final ValueChanged<int> onTap;
  final VoidCallback onCreate;
  final String? avatarUrl;
  final String initial;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final buttons = [
      for (var i = 0; i < items.length; i++)
        Expanded(
          child: _TabButton(
            item: items[i],
            selected: current == i,
            onTap: () => onTap(i),
            avatarUrl: avatarUrl,
            initial: initial,
          ),
        ),
    ];
    return ColoredBox(
      color: colors.background,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            0,
          ),
          child: DecoratedBox(
            key: const Key('tab-bar'),
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: colors.border),
              boxShadow: AppShadows.float,
            ),
            child: SizedBox(
              height: 64,
              child: Row(
                children: [
                  ...buttons.take(2),
                  Expanded(child: _CreateButton(onTap: onCreate)),
                  ...buttons.skip(2),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateButton extends StatelessWidget {
  const _CreateButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: AppLocalizations.of(context).commonCreate,
      child: InkResponse(
        key: const Key('nav-create'),
        onTap: onTap,
        radius: 32,
        child: Center(
          child: Container(
            width: 52,
            height: 40,
            decoration: BoxDecoration(
              color: colors.brandText,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Icon(AppIcons.plus, size: 24, color: colors.background),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.item,
    required this.selected,
    required this.onTap,
    required this.avatarUrl,
    required this.initial,
  });

  final _TabItem item;
  final bool selected;
  final VoidCallback onTap;
  final String? avatarUrl;
  final String initial;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final icon = item.icon;
    return Semantics(
      button: true,
      selected: selected,
      label: item.badge > 0 ? '${item.label} ${item.badge}' : item.label,
      child: Tooltip(
        message: item.label,
        excludeFromSemantics: true,
        child: InkResponse(
          key: Key('nav-${item.id}'),
          onTap: onTap,
          radius: 32,
          child: Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (icon != null)
                  Icon(
                    selected ? item.selectedIcon : icon,
                    size: 28,
                    color: selected
                        ? colors.foreground
                        : colors.mutedForeground,
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? colors.foreground
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: CircleAvatar(
                      radius: 13,
                      backgroundColor: colors.muted,
                      foregroundColor: colors.foreground,
                      foregroundImage: avatarUrl == null
                          ? null
                          : NetworkImage(avatarUrl!),
                      child: ExcludeSemantics(
                        child: Text(
                          initial,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                    ),
                  ),
                if (item.badge > 0)
                  Positioned(
                    right: -8,
                    top: -6,
                    child: ExcludeSemantics(child: CountBadge(item.badge)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small orange count on an icon.
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 18),
    height: 18,
    padding: const EdgeInsets.symmetric(horizontal: 5),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: context.colors.brandText,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      border: Border.all(color: context.colors.background, width: 2),
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10,
        fontWeight: FontWeight.w800,
        height: 1,
      ),
    ),
  );
}

/// Opens the side panel. Carries the unread notification count.
class MenuButton extends ConsumerWidget {
  const MenuButton({super.key, this.onBand = false});

  /// White disc over the orange Explore band.
  final bool onBand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final unread = ref.watch(notificationBadgeProvider);
    return Semantics(
      button: true,
      label: unread > 0
          ? '${MaterialLocalizations.of(context).openAppDrawerTooltip}, '
                '${l10n.notifBell} $unread'
          : MaterialLocalizations.of(context).openAppDrawerTooltip,
      child: InkResponse(
        key: const Key('menu-button'),
        radius: 28,
        onTap: () {
          HapticFeedback.selectionClick();
          PushDrawer.maybeOf(context)?.open();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Center(
            widthFactor: 1,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: onBand ? Colors.white : colors.card,
                    shape: BoxShape.circle,
                    border: onBand ? null : Border.all(color: colors.border),
                  ),
                  child: Icon(
                    AppIcons.list,
                    size: 22,
                    color: onBand
                        ? AppColors.light.foreground
                        : colors.foreground,
                  ),
                ),
                if (unread > 0)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: ExcludeSemantics(
                      child: CountBadge(
                        unread,
                        key: const Key('account-unread'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Side panel: the two saved shelves up front, then everything that is not a
/// tab, as one list of actions.
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.colors;
    final unread = ref.watch(notificationBadgeProvider);
    final session = ref.watch(sessionControllerProvider);
    final me = session is SessionAuthenticated ? session.user : null;

    void open(String route) {
      PushDrawer.maybeOf(context)?.close();
      GoRouter.of(context).push(route);
    }

    Widget shelf(String id, IconData icon, String label, String route) =>
        Expanded(
          child: Semantics(
            button: true,
            child: InkWell(
              key: Key('account-$id'),
              borderRadius: BorderRadius.circular(AppRadius.card),
              onTap: () => open(route),
              child: Container(
                height: 76,
                decoration: BoxDecoration(
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 24, color: colors.brandText),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    Widget row(
      String id,
      IconData icon,
      String label,
      VoidCallback onTap, {
      Color? color,
      int badge = 0,
    }) => InkWell(
      key: Key('account-$id'),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(color: color),
                ),
              ),
              if (badge > 0) ...[
                CountBadge(badge),
                const SizedBox(width: AppSpacing.sm),
              ],
              Icon(icon, size: 22, color: color),
            ],
          ),
        ),
      ),
    );

    Widget group(List<Widget> rows) => Material(
      color: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(height: 1, indent: AppSpacing.lg, color: colors.border),
            rows[i],
          ],
        ],
      ),
    );

    return Material(
      key: const Key('app-drawer'),
      color: colors.background,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.page),
          children: [
            const BrandHeader(size: 36),
            const SizedBox(height: AppSpacing.lg),
            if (me != null) ...[
              InkWell(
                key: const Key('account-profile'),
                borderRadius: BorderRadius.circular(AppRadius.card),
                onTap: () {
                  PushDrawer.maybeOf(context)?.close();
                  GoRouter.of(context).go(Routes.profile);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: [
                      UserAvatar(
                        author: PostAuthor(
                          id: me.id,
                          name: me.displayName,
                          avatarUrl: me.avatarUrl,
                        ),
                        radius: 22,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          me.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      Icon(
                        AppIcons.caretRight,
                        size: 18,
                        color: colors.mutedForeground,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            Row(
              children: [
                shelf('saved', AppIcons.heart, l10n.navSaved, Routes.saved),
                const SizedBox(width: AppSpacing.sm),
                shelf(
                  'collections',
                  AppIcons.bookmarkSimple,
                  l10n.collectionsTitle,
                  Routes.collections,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            group([
              row(
                'notifications',
                AppIcons.bell,
                l10n.notifBell,
                () => open(Routes.notifications),
                badge: unread,
              ),
              row(
                'planner',
                AppIcons.path,
                l10n.navAiPlanner,
                () => open(Routes.aiPlanner),
              ),
              row(
                'reservations',
                AppIcons.receipt,
                l10n.reservationsTitle,
                () => open(Routes.reservations),
              ),
              row(
                'community',
                AppIcons.chatsCircle,
                l10n.navCommunity,
                () => open(Routes.community),
              ),
              row(
                'calendar',
                AppIcons.calendarDots,
                l10n.calendarTitle,
                () => open(Routes.calendar),
              ),
            ]),
            const SizedBox(height: AppSpacing.md),
            group([
              row(
                'settings',
                AppIcons.gearSix,
                l10n.navSettings,
                () => open(Routes.settings),
              ),
              row(
                'support',
                AppIcons.headset,
                l10n.settingsSupport,
                () => open(Routes.support),
              ),
              row('logout', AppIcons.signOut, l10n.commonLogout, () {
                PushDrawer.maybeOf(context)?.close();
                ref.read(sessionControllerProvider.notifier).logout();
              }, color: colors.destructive),
            ]),
          ],
        ),
      ),
    );
  }
}

/// What the "+" button offers.
Future<void> showCreateSheet(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  final router = GoRouter.of(context);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) {
      Widget action(String id, IconData icon, String label, String route) =>
          ListTile(
            key: Key('create-$id'),
            minVerticalPadding: AppSpacing.md,
            leading: Icon(icon, color: sheet.colors.brandText),
            title: Text(label, style: Theme.of(sheet).textTheme.titleSmall),
            onTap: () {
              Navigator.of(sheet).pop();
              router.push(route);
            },
          );
      return SafeArea(
        child: Column(
          key: const Key('create-sheet'),
          mainAxisSize: MainAxisSize.min,
          children: [
            action(
              'plan',
              AppIcons.path,
              l10n.plannerNewChat,
              Routes.aiPlanner,
            ),
            action(
              'trip',
              AppIcons.suitcaseRolling,
              l10n.tripCreateTitle,
              Routes.tripNew,
            ),
            action(
              'post',
              AppIcons.pencilSimple,
              l10n.communityNewPost,
              Routes.communityCompose,
            ),
            action(
              'message',
              AppIcons.chatCircle,
              l10n.chatNew,
              Routes.chatNew,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      );
    },
  );
}
