import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_palette.dart';
import '../theme/ls_canvas.dart';
import '../../features/transfer/presentation/providers/transfer_provider.dart';
import 'droid_logo.dart';

class LsScaffold extends ConsumerWidget {
  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;

  const LsScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String path = '/';
    try {
      path = GoRouter.of(context).routerDelegate.currentConfiguration.uri.path;
    } catch (_) {}
    int activeIndex = 0;
    if (path.startsWith('/devices')) {
      activeIndex = 1;
    } else if (path.startsWith('/transfer')) {
      activeIndex = 2;
    } else if (path.startsWith('/history')) {
      activeIndex = 3;
    } else if (path.startsWith('/settings')) {
      activeIndex = 4;
    }

    final activeCount = ref.watch(
      transferProvider.select(
        (sessions) => sessions
            .where(
              (s) =>
                  s.status == 'pending' ||
                  s.status == 'accepted' ||
                  s.status == 'transferring',
            )
            .length,
      ),
    );

    return Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: true,
      appBar: appBar,
      floatingActionButton: floatingActionButton,
      body: BackgroundCanvas(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 700;
            if (isWide) {
              return Row(
                children: [
                  _buildSidebar(context, activeIndex, activeCount),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: kToolbarHeight + 16,
                        left: 16,
                        right: 16,
                        bottom: 16,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: body,
                      ),
                    ),
                  ),
                ],
              );
            } else {
              return Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: kToolbarHeight + 20,
                        bottom: 96,
                      ),
                      child: body,
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16 + MediaQuery.of(context).padding.bottom,
                    child: _buildBottomNav(context, activeIndex, activeCount),
                  ),
                ],
              );
            }
          },
        ),
      ),
    );
  }

  Widget _buildBottomNav(
    BuildContext context,
    int activeIndex,
    int activeCount,
  ) {
    final p = context.palette;
    final navItems = _getNavItems(activeCount);

    return Container(
      height: 64,
      decoration: BoxDecoration(
        color: p.navGlass,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: p.divider, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(navItems.length, (index) {
            final item = navItems[index];
            final isSelected = activeIndex == index;
            return _buildNavButton(
              context,
              index: index,
              item: item,
              isSelected: isSelected,
            );
          }),
        ),
      ),
    );
  }

  Widget _buildSidebar(BuildContext context, int activeIndex, int activeCount) {
    final p = context.palette;
    final navItems = _getNavItems(activeCount);

    return Container(
      width: 80,
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.navGlass,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.divider, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(4, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          const SizedBox(height: 24),
          const DroidLogo(size: 28),
          const SizedBox(height: 48),
          Expanded(
            child: ListView.separated(
              itemCount: navItems.length,
              separatorBuilder: (_, __) => const SizedBox(height: 16),
              itemBuilder: (context, index) {
                final item = navItems[index];
                final isSelected = activeIndex == index;
                return Center(
                  child: _buildNavButton(
                    context,
                    index: index,
                    item: item,
                    isSelected: isSelected,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildNavButton(
    BuildContext context, {
    required int index,
    required _NavItem item,
    required bool isSelected,
  }) {
    final p = context.palette;
    Color iconColor = p.textFaint;
    Color? bgTint;

    if (isSelected) {
      iconColor = item.key == 'devices' ? p.cyan : p.azureBright;
      bgTint = p.glassTintAzure;
    }

    Widget iconWidget = Icon(
      isSelected ? item.activeIcon : item.icon,
      size: 24,
      color: iconColor,
    );

    if (item.badgeCount > 0) {
      iconWidget = Stack(
        clipBehavior: Clip.none,
        children: [
          iconWidget,
          Positioned(
            right: -8,
            top: -6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [p.azure, p.cyan]),
                borderRadius: BorderRadius.circular(99),
                boxShadow: [
                  BoxShadow(
                    color: p.azure.withValues(alpha: 0.4),
                    blurRadius: 6,
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Text(
                '${item.badgeCount}',
                style: TextStyle(
                  color: p.textOnAccent,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Tooltip(
      message: item.label,
      child: GestureDetector(
        onTap: () {
          final paths = ['/', '/devices', '/transfer', '/history', '/settings'];
          context.go(paths[index]);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 52,
          height: 44,
          decoration: BoxDecoration(
            color: bgTint ?? Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: iconWidget,
        ),
      ),
    );
  }

  List<_NavItem> _getNavItems(int activeCount) {
    return [
      _NavItem(
        key: 'home',
        label: 'Home',
        icon: Icons.home_outlined,
        activeIcon: Icons.home,
      ),
      _NavItem(
        key: 'devices',
        label: 'Devices',
        icon: Icons.radar,
        activeIcon: Icons.radar,
      ),
      _NavItem(
        key: 'transfers',
        label: 'Connections',
        icon: Icons.swap_vert_outlined,
        activeIcon: Icons.swap_vert,
        badgeCount: activeCount,
      ),
      _NavItem(
        key: 'history',
        label: 'History',
        icon: Icons.history_outlined,
        activeIcon: Icons.history,
      ),
      _NavItem(
        key: 'settings',
        label: 'Settings',
        icon: Icons.settings_outlined,
        activeIcon: Icons.settings,
      ),
    ];
  }
}

class _NavItem {
  final String key;
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final int badgeCount;

  _NavItem({
    required this.key,
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.badgeCount = 0,
  });
}
