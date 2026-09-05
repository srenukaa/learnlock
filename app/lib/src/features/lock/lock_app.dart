import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'quiz_overlay_screen.dart';

class LockApp extends StatelessWidget {
  const LockApp({super.key, required this.packageName});

  final String packageName;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LearnLock',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      debugShowCheckedModeBanner: false,
      // LockActivity is started with `/lock?package=...` as the platform
      // initial route. MaterialApp with `home` would still try to resolve
      // that route via onGenerateRoute and throw "Could not navigate to
      // initial route". Provide handlers so any route shows the lock screen.
      home: QuizOverlayScreen(targetPackage: packageName),
      onGenerateRoute: (settings) => MaterialPageRoute(
        builder: (_) => QuizOverlayScreen(targetPackage: packageName),
        settings: settings,
      ),
      onUnknownRoute: (settings) => MaterialPageRoute(
        builder: (_) => QuizOverlayScreen(targetPackage: packageName),
        settings: settings,
      ),
    );
  }
}
