import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/core/di/providers.dart';
import 'src/core/router/app_router.dart';
import 'src/core/theme/app_theme.dart';
import 'src/core/theme/theme_controller.dart';
import 'src/features/lock/lock_app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final route = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
  if (route.startsWith('/lock')) {
    final uri = Uri.parse(route);
    final pkg = uri.queryParameters['package'] ?? '';
    runApp(ProviderScope(child: LockApp(packageName: pkg)));
    return;
  }
  runApp(const ProviderScope(child: LearnLockApp()));
}

class LearnLockApp extends ConsumerStatefulWidget {
  const LearnLockApp({super.key});

  @override
  ConsumerState<LearnLockApp> createState() => _LearnLockAppState();
}

class _LearnLockAppState extends ConsumerState<LearnLockApp> {
  @override
  void initState() {
    super.initState();
    _restoreThemeMode();
  }

  Future<void> _restoreThemeMode() async {
    final mode = await ref.read(settingsStoreProvider).themeMode();
    if (mounted) ref.read(themeModeProvider.notifier).set(mode);
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'LearnLock',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
