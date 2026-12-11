// lib/features/common/shell.dart
//
// Bottom navigation shell used by the client, artist and admin areas.
// Each tab is a StatefulShellRoute branch, so tabs keep their own stack
// and Android back behaves correctly (requirement E).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class NavItem {
  const NavItem(this.icon, this.selectedIcon, this.label, {this.badge});
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  /// Optional wrapper for the icon, e.g. a live count badge.
  final Widget Function(Widget icon)? badge;

  Widget iconWidget(bool selected) {
    final i = Icon(selected ? selectedIcon : icon);
    return badge == null ? i : badge!(i);
  }
}

class RoleShell extends StatelessWidget {
  const RoleShell({super.key, required this.shell, required this.items});

  final StatefulNavigationShell shell;
  final List<NavItem> items;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    void go(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

    if (wide) {
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              NavigationRail(
                selectedIndex: shell.currentIndex,
                onDestinationSelected: go,
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final it in items)
                    NavigationRailDestination(
                      icon: it.iconWidget(false),
                      selectedIcon: it.iconWidget(true),
                      label: Text(it.label),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: shell),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: go,
        destinations: [
          for (final it in items)
            NavigationDestination(
              icon: it.iconWidget(false),
              selectedIcon: it.iconWidget(true),
              label: it.label,
            ),
        ],
      ),
    );
  }
}

/// Temporary page for screens that are built in the next steps.
class ComingSoon extends StatelessWidget {
  const ComingSoon({super.key, required this.title, this.icon = Icons.construction_rounded});
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('Coming in the next build step', style: TextStyle(color: Theme.of(context).hintColor)),
          ],
        ),
      ),
    );
  }
}
