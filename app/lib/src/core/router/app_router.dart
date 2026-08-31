// ignore_for_file: avoid_print
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../di/providers.dart';
import '../../features/home/home_shell.dart';
import '../../features/lock/quiz_overlay_screen.dart';
import '../../features/onboarding/onboarding_flow.dart';
import '../../features/settings/topic_selection_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final settings = ref.read(settingsStoreProvider);
  return GoRouter(
    initialLocation: '/',
    // Re-evaluate redirect immediately when onboarded flag is set/cleared.
    refreshListenable: settings.routerRefresh,
    redirect: (context, state) async {
      // Fast synchronous path: if we already know onboarded==true (just set
      // during onboarding), return without async hop so navigation is instant
      // and cannot race with SharedPreferences write.
      final bool onboarded;
      if (settings.hasCachedOnboarded) {
        onboarded = settings.onboardedSync;
      } else {
        onboarded = await settings.onboarded();
      }
      final goingToOnboarding = state.matchedLocation == '/onboarding';
      final isLock = state.matchedLocation == '/lock';
      print('🔀 Router redirect: loc=${state.matchedLocation} onboarded=$onboarded hasCached=${settings.hasCachedOnboarded} sync=${settings.onboardedSync} -> ${!onboarded && !goingToOnboarding && !isLock ? "/onboarding" : onboarded && goingToOnboarding ? "/" : "null"}');
      if (!onboarded && !goingToOnboarding && !isLock) return '/onboarding';
      if (onboarded && goingToOnboarding) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const HomeShell()),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingFlow(),
      ),
      GoRoute(
        path: '/settings/topics',
        builder: (context, state) => const TopicSelectionScreen(),
      ),
      GoRoute(
        path: '/lock',
        builder: (context, state) {
          final pkg = state.uri.queryParameters['package'] ?? '';
          return QuizOverlayScreen(targetPackage: pkg);
        },
      ),
    ],
  );
});
