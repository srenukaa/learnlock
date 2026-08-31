import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../apps/apps_screen.dart';
import '../settings/settings_screen.dart';
import 'home_dashboard.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});
  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navIndex = ref.watch(navIndexProvider);
    
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.lock_rounded, size: 18, color: AppColors.ink),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'LearnLock',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                        letterSpacing: -0.5,
                        color: isDark ? AppColors.inkDark : AppColors.ink,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: Icon(Icons.notifications_outlined, color: isDark ? AppColors.inkDark : AppColors.ink),
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      ),
      body: IndexedStack(
        index: navIndex,
        children: [
          const HomeDashboard(),
          const AppsScreen(),
          SettingsScreen(onManageApps: () => ref.read(navIndexProvider.notifier).state = 1),
        ],
      ),
      bottomNavigationBar: AppBottomNav(
        items: const [
          AppNavItem(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Home'),
          AppNavItem(icon: Icons.grid_view_outlined, activeIcon: Icons.grid_view_rounded, label: 'Apps'),
          AppNavItem(icon: Icons.settings_outlined, activeIcon: Icons.settings_rounded, label: 'Settings'),
        ],
        currentIndex: navIndex,
        onTap: (i) {
          if (i == 0) ref.read(refreshTickProvider.notifier).state++;
          ref.read(navIndexProvider.notifier).state = i;
        },
      ),
    );
  }
}
