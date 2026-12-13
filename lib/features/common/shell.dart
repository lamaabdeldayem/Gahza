// lib/features/common/shell.dart
//
// Bottom navigation shell used by the client, artist and admin areas.
// Each tab is a StatefulShellRoute branch, so tabs keep their own stack
// and Android back behaves correctly (requirement E).
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

class NavItem {
  const NavItem(this.icon, this.selectedIcon, this.label);
  final IconData icon;
  final IconData selectedIcon;
  final String label;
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
                      icon: Icon(it.icon),
                      selectedIcon: Icon(it.selectedIcon),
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
              icon: Icon(it.icon),
              selectedIcon: Icon(it.selectedIcon),
              label: it.label,
            ),
        ],
      ),
    );
  }
}
