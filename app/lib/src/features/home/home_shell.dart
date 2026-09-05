import 'dart:async';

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

class _HomeShellState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  Timer? _permTimer;
  bool _lastHadCritical = true;
  DateTime _lastSnack = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Periodic revocation check every 5s even when not on Home — shows SnackBar on any tab
    _permTimer = Timer.periodic(const Duration(seconds: 5), (_) => _checkPerms());
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPerms());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkPerms();
  }

  Future<void> _checkPerms() async {
    try {
      final native = ref.read(nativeProvider);
      final usage = await native.hasUsageAccess();
      final overlay = await native.canDrawOverlays();
      final hasCritical = usage && overlay;
      if (!hasCritical && _lastHadCritical) {
        // Throttle SnackBar to once per 10s
        final now = DateTime.now();
        if (now.difference(_lastSnack).inSeconds >= 10 && mounted) {
          _lastSnack = now;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Permissions revoked — guard paused. Tap to fix in Settings.'), duration: Duration(seconds: 4)),
          );
        }
      }
      _lastHadCritical = hasCritical;
    } catch (_) {}
  }

  @override
  void dispose() {
    _permTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navIndex = ref.watch(navIndexProvider);
    
    return Scaffold(
      extendBody: true,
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
                    ClipOval(
                      child: Image.asset(
                        'assets/images/learnlock_hero.jpg',
                        width: 36,
                        height: 36,
                        fit: BoxFit.cover,
                        cacheWidth: 72,
                        errorBuilder: (c, e, s) => Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                          child: const Icon(Icons.lock_rounded, size: 18, color: AppColors.ink),
                        ),
                      ),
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
