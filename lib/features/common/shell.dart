// lib/features/common/shell.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n.dart';
import '../../core/layout.dart';
import '../../core/theme.dart';

class NavItem {
  const NavItem(this.icon, this.selectedIcon, this.label, [this.arabicLabel, this.badge]);

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final String? arabicLabel;

  /// Optional wrapper for the icon, e.g. a live unread / new-requests badge.
  final Widget Function(Widget icon)? badge;

  Widget iconWidget(bool selected) {
    final i = Icon(selected ? selectedIcon : icon);
    return badge == null ? i : badge!(i);
  }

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
    final wide = Layout.isWide(context);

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
      final t = Theme.of(context);
      final railColor = t.navigationRailTheme.backgroundColor ?? t.colorScheme.surface;
      return Scaffold(
        body: Row(
          children: [
            // The rail's colour runs to the screen edge, under the notch /
            // Dynamic Island; its buttons stay inside the safe area.
            ColoredBox(
              color: railColor,
              child: SafeArea(
                right: false,
                // Landscape phones are short: the rail scrolls rather than
                // overflowing when its tabs don't fit.
                child: LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: IntrinsicHeight(
                        child: NavigationRail(
                          backgroundColor: railColor,
                          selectedIndex: shell.currentIndex,
                          onDestinationSelected: go,
                          labelType: NavigationRailLabelType.all,
                          destinations: [
                            for (final item in items)
                              NavigationRailDestination(
                                icon: item.iconWidget(false),
                                selectedIcon: item.iconWidget(true),
                                label: Text(item.localizedLabel(context)),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: MediaQuery.removePadding(context: context, removeLeft: true, child: shell),
            ),
          ],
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
              icon: item.iconWidget(false),

              selectedIcon: item.iconWidget(true),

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
      backgroundColor: ZColors.porcelain,
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(color: ZColors.blush, shape: BoxShape.circle),
                child: Icon(icon, size: 34, color: ZColors.rosewood),
              ),
              const SizedBox(height: 18),
              Text(title, textAlign: TextAlign.center, style: ZType.display(size: 28)),
              const SizedBox(height: 6),
              Text(
                context.tr('Coming in the next build step', 'سيتم إضافة هذه الصفحة قريباً'),
                textAlign: TextAlign.center,
                style: ZType.ui(size: 13.5, color: ZColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
