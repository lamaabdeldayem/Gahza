// lib/features/common/shell.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n.dart';

class NavItem {
  const NavItem(this.icon, this.selectedIcon, this.label, [this.arabicLabel]);

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final String? arabicLabel;

  String localizedLabel(BuildContext context) {
    final ar =
        arabicLabel ??
        switch (label) {
          'Home' => 'الرئيسية',
          'Discover' => 'اكتشف',
          'Match' => 'الترشيحات',
          'Bookings' => 'الحجوزات',
          'Chats' => 'المحادثات',
          'Profile' => 'حسابي',
          'Requests' => 'الطلبات',
          'Calendar' => 'التقويم',
          'Portfolio' => 'أعمالي',
          'Favorites' => 'المفضلة',
          'Artists' => 'الأرتست',
          'Reports' => 'البلاغات',
          _ => label,
        };

    return context.tr(label, ar);
  }
}

class RoleShell extends StatelessWidget {
  const RoleShell({super.key, required this.shell, required this.items});

  final StatefulNavigationShell shell;
  final List<NavItem> items;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;

    void go(int index) {
      shell.goBranch(
        index,

        // Preserve a tab's navigation stack
        // when switching to another tab.
        //
        // Tapping the current tab again
        // returns to that tab's initial route.
        initialLocation: index == shell.currentIndex,
      );
    }

    // Tablets and wide screens.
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
                  for (final item in items)
                    NavigationRailDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: Text(item.localizedLabel(context)),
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

    // Mobile navigation.
    return Scaffold(
      body: shell,

      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: go,

        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,

        destinations: [
          for (final item in items)
            NavigationDestination(
              icon: Icon(item.icon),

              selectedIcon: Icon(item.selectedIcon),

              label: item.localizedLabel(context),
            ),
        ],
      ),
    );
  }
}

/// Temporary screen used until teammates'
/// feature implementations are integrated.
class ComingSoon extends StatelessWidget {
  const ComingSoon({
    super.key,
    required this.title,
    this.icon = Icons.construction_rounded,
  });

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

            Text(
              context.tr(
                'Coming in the next build step',
                'سيتم إضافة هذه الصفحة قريباً',
              ),
              style: TextStyle(color: Theme.of(context).hintColor),
            ),
          ],
        ),
      ),
    );
  }
}
