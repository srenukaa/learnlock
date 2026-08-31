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
      // Android starts this dedicated FlutterActivity with `/lock?...` as the
      // platform route. This app has a single lock surface, so explicitly use
      // `/` and pass the package through the constructor instead.
      initialRoute: '/',
      // Strict plan: QuizOverlayScreen is the overlay shown when the
      // target app's timer expires. It fetches from local DB, enforces
      // PopScope anti-bypass, and unlocks via MethodChannel.
      home: QuizOverlayScreen(targetPackage: packageName),
    );
  }
}
