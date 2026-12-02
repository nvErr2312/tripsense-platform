import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/design/app_tokens.dart';
import '../../app/routes.dart';
import '../../core/ui/brand.dart';
import '../../l10n/gen/app_localizations.dart';
import '../auth/presentation/session_controller.dart';
import '../chat/presentation/chat_controller.dart';
import '../notifications/presentation/notifications_screen.dart';

/// Header + bottom navigation shared by the five top-level traveler tabs.
/// Mirrors the web mobile layout: logo and user menu on top, five tabs below.
class MainShell extends ConsumerWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final unreadChat = ref.watch(chatUnreadProvider).value?.messages ?? 0;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppSpacing.page,
        toolbarHeight: 64,
        title: const BrandHeader(size: 36),
        actions: const [
          NotificationBell(),
          _UserMenu(),
          SizedBox(width: AppSpacing.page),
        ],
      ),
      body: navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: colors.border.withValues(alpha: 0.6)),
          ),
        ),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: (index) => navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          ),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.explore_outlined),
              selectedIcon: const _ActiveTab(Icon(Icons.explore)),
              label: l10n.navExplore,
            ),
            NavigationDestination(
              icon: Badge(
                key: const Key('chat-badge'),
                isLabelVisible: unreadChat > 0,
                label: Text(unreadChat > 99 ? '99+' : '$unreadChat'),
                child: const Icon(Icons.chat_bubble_outline),
              ),
              selectedIcon: const _ActiveTab(Icon(Icons.chat_bubble)),
              label: l10n.navChat,
            ),
            NavigationDestination(
              icon: const Icon(Icons.place_outlined),
              selectedIcon: const _ActiveTab(Icon(Icons.place)),
              label: l10n.navTrips,
            ),
            NavigationDestination(
              icon: const Icon(Icons.auto_awesome_outlined),
              selectedIcon: const _ActiveTab(Icon(Icons.auto_awesome)),
              label: l10n.navAiPlanner,
            ),
            NavigationDestination(
              icon: const Icon(Icons.favorite_border),
              selectedIcon: const _ActiveTab(Icon(Icons.favorite)),
              label: l10n.navSaved,
            ),
          ],
        ),
      ),
    );
  }
}

enum _MenuAction { community, reservations, profile, settings, logout }

/// Round avatar opening the account menu (web header user menu).
class _UserMenu extends ConsumerWidget {
  const _UserMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    final user = session is SessionAuthenticated ? session.user : null;
    final initial = (user?.displayName ?? '?').characters.first.toUpperCase();

    return PopupMenuButton<_MenuAction>(
      key: const Key('user-menu'),
      tooltip: l10n.navProfile,
      offset: const Offset(0, 48),
      onSelected: (action) {
        switch (action) {
          case _MenuAction.community:
            context.push(Routes.community);
          case _MenuAction.reservations:
            context.push(Routes.reservations);
          case _MenuAction.profile:
            context.push(Routes.profile);
          case _MenuAction.settings:
            context.push(Routes.settings);
          case _MenuAction.logout:
            ref.read(sessionControllerProvider.notifier).logout();
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _MenuAction.community,
          child: _MenuRow(Icons.forum_outlined, l10n.navCommunity),
        ),
        PopupMenuItem(
          value: _MenuAction.reservations,
          child: _MenuRow(Icons.receipt_long_outlined, l10n.reservationsTitle),
        ),
        PopupMenuItem(
          value: _MenuAction.profile,
          child: _MenuRow(Icons.person_outline, l10n.navProfile),
        ),
        PopupMenuItem(
          value: _MenuAction.settings,
          child: _MenuRow(Icons.settings_outlined, l10n.navSettings),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: _MenuAction.logout,
          child: _MenuRow(Icons.logout, l10n.commonLogout),
        ),
      ],
      child: CircleAvatar(
        radius: 18,
        backgroundColor: context.colors.secondary,
        foregroundImage: user?.avatarUrl == null
            ? null
            : NetworkImage(user!.avatarUrl!),
        child: Text(
          initial,
          style: Theme.of(
            context,
          ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20),
      const SizedBox(width: AppSpacing.md),
      Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
    ],
  );
}

/// Selected tab icon with a short brand-colour bar above it.
class _ActiveTab extends StatelessWidget {
  const _ActiveTab(this.icon);

  final Widget icon;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    alignment: Alignment.center,
    children: [
      icon,
      Positioned(
        top: -11,
        child: Container(
          width: 22,
          height: 3,
          decoration: BoxDecoration(
            color: context.colors.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    ],
  );
}
