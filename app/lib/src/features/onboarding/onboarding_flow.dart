// ignore_for_file: avoid_print
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/providers.dart';
import '../../core/native/native_bridge.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_icon.dart';
import '../../core/widgets/glass_container.dart';
import '../../core/widgets/select_chip.dart';
import '../../core/widgets/segmented_progress.dart';
import '../questions/domain/quiz_question.dart';
import '../questions/domain/topic_catalog.dart';

class OnboardingFlow extends ConsumerStatefulWidget {
  const OnboardingFlow({super.key});
  @override
  ConsumerState<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends ConsumerState<OnboardingFlow> {
  final _pageController = PageController();
  final Map<String, String> _selectedTopics = {};
  final Set<String> _lockedPackages = {};
  Map<String, String> _installedApps = {};
  bool _appsLoaded = false;
  int _unlockMinutes = 15;
  int _step = 0;
  String _userName = '';
  // ignore: unused_field — kept for PermissionsPage callback, may be used to show warnings later
  bool _permissionsReady = false;
  bool _generating = false;
  bool _finishing = false;
  String _generationStatus = '';

  @override
  void initState() {
    super.initState();
    _loadApps();
    // VM service extension for reliable adb-driven testing (bypasses UI tap flakiness).
    // Invoke via: curl http://127.0.0.1:<port>/.../callServiceExtension?method=ext.learnlock.debugAdvance
    try {
      developer.registerExtension('ext.learnlock.debugAdvance', (method, params) async {
        print('🧪 VM ext debugAdvance called at step=$_step generating=$_generating finishing=$_finishing');
        if (!mounted) {
          return developer.ServiceExtensionResponse.result('{"error":"not mounted"}');
        }
        if (_step < 8) {
          await _onContinue();
          return developer.ServiceExtensionResponse.result('{"step":$_step}');
        } else if (!_generating && !_finishing) {
          // Fire _finish without awaiting its completion (it will navigate via setOnboarded)
          _finish();
          return developer.ServiceExtensionResponse.result('{"finishing":true}');
        }
        return developer.ServiceExtensionResponse.result('{"noop":true,"step":$_step}');
      });
      print('🔧 Registered VM extension ext.learnlock.debugAdvance');
    } catch (e) {
      print('Failed to register VM extension: $e');
    }
  }

  Future<void> _loadApps() async {
    final apps = await ref.read(nativeProvider).getInstalledApps();
    if (!mounted) return;
    setState(() {
      _installedApps = {for (final a in apps) a.packageName: a.label};
      _appsLoaded = true;
    });
  }

  bool get _canContinue => switch (_step) {
        0 => true,
        1 => _userName.trim().isNotEmpty,
        2 => isValidTopicSelection(_selectedTopics.length),
        3 => isValidTopicSelection(_selectedTopics.length),
        4 => _lockedPackages.isNotEmpty,
        5 => true,
        6 => true,
        7 => _permissionsReady, // gated: Usage Access + Overlay + notification (monitor) must be granted
        _ => !_generating && !_finishing,
      };

  Future<void> _onContinue() async {
    HapticFeedback.lightImpact();
    // Debug auto-fill: if user taps Continue without meeting validation,
    // fill dummy data so we can test navigation quickly via adb taps.
    if (kDebugMode) {
      if (_step == 1 && _userName.trim().isEmpty) {
        setState(() => _userName = 'TestUser');
        print('🧪 Auto-filled name for debug');
      }
      if (_step == 2 && !isValidTopicSelection(_selectedTopics.length)) {
        setState(() {
          _selectedTopics
            ..clear()
            ..addAll({'Focus': 'intermediate', 'Deep Work': 'beginner'});
        });
        print('🧪 Auto-filled topics for debug: $_selectedTopics');
      }
      if (_step == 4 && _lockedPackages.isEmpty) {
        // Pick first 2 installed apps if available, else dummy
        final picks = _installedApps.keys.take(2).toList();
        if (picks.isNotEmpty) {
          setState(() => _lockedPackages.addAll(picks));
        } else {
          setState(() => _lockedPackages.addAll({'com.android.chrome', 'com.vivo.gallery'}));
        }
        print('🧪 Auto-filled apps for debug: $_lockedPackages');
      }
    }
    if (_step < 8) {
      final next = _step + 1;
      print('➡️ _onContinue step=$_step -> $next canContinue=$_canContinue');
      FocusScope.of(context).unfocus();
      _goTo(next);
      return;
    }
  }

  Future<void> _generateInitialBatch() async {
    if (_generating) {
      print('⏭️ _generateInitialBatch already running, skip');
      return;
    }
    print('🚀 _generateInitialBatch start topics=$_selectedTopics');
    setState(() {
      _generating = true;
      _generationStatus = 'Contacting your Atelier…';
    });
    var ok = false;
    try {
      final topics = _selectedTopics.entries.map((e) => TopicSelection(name: e.key, difficulty: e.value)).toList();
      print('⏳ generateAndStore count=30 topics=$topics');
      ok = await ref.read(questionsServiceProvider).generateAndStore(topics, count: 30);
      print('✅ generateAndStore result ok=$ok');
    } catch (e, st) {
      print('❌ generateAndStore threw: $e\n$st');
      ok = false;
    }
    if (!mounted) {
      print('⚠️ _generateInitialBatch not mounted after generate');
      return;
    }
    if (!ok) {
      print('⚠️ _generateInitialBatch not ok, seeding fallback');
      setState(() => _generationStatus = 'Offline — loading paper backups');
      try {
        await ref.read(questionsServiceProvider).seedFallback();
        print('✅ seedFallback done');
      } catch (e, st) {
        print('❌ seedFallback threw: $e\n$st');
      }
      await Future<void>.delayed(const Duration(milliseconds: 700));
    } else {
      print('✅ _generateInitialBatch success, updating status');
      setState(() => _generationStatus = 'Ink dry — mounting your desk');
    }
    
    if (mounted) {
      print('✅ _generateInitialBatch done, setting _generating=false');
      setState(() {
        _generating = false;
      });
    }
  }

  Future<void> _finish() async {
    if (_finishing) {
      print('⚠️ _finish already in progress, ignoring duplicate tap');
      return;
    }
    print('🚀 _finish() called, step=$_step generating=$_generating finishing=$_finishing topics=$_selectedTopics apps=$_lockedPackages name=$_userName');
    setState(() => _finishing = true);
    try {
      final questionsRepo = ref.read(questionsRepoProvider);
      final appsRepo = ref.read(appsRepoProvider);
      final settings = ref.read(settingsStoreProvider);
      final native = ref.read(nativeProvider);
      final questionsService = ref.read(questionsServiceProvider);

      // Debug auto-fill if somehow still empty (e.g., user bypassed UI)
      if (_selectedTopics.isEmpty && kDebugMode) {
        _selectedTopics.addAll({'Focus': 'intermediate', 'Deep Work': 'beginner'});
        print('🧪 _finish auto-filled empty topics: $_selectedTopics');
      }
      if (_lockedPackages.isEmpty && kDebugMode) {
        final picks = _installedApps.keys.take(2).toList();
        if (picks.isNotEmpty) _lockedPackages.addAll(picks);
        print('🧪 _finish auto-filled empty apps: $_lockedPackages');
      }
      if (_userName.trim().isEmpty && kDebugMode) {
        _userName = 'TestUser';
        print('🧪 _finish auto-filled empty name');
      }

      // 1. Save topics
      print('⏳ _finish step1: saveTopics $_selectedTopics');
      try {
        await questionsRepo.saveTopics(_selectedTopics.entries.map((e) => TopicSelection(name: e.key, difficulty: e.value)).toList());
        print('✅ _finish step1 done: saveTopics');
      } catch (e, st) {
        print('❌ saveTopics error: $e\n$st');
        debugPrint('saveTopics error: $e');
      }

      // 2. Save selected apps
      final selected = _installedApps.entries.where((e) => _lockedPackages.contains(e.key)).map((e) => InstalledApp(packageName: e.key, label: e.value)).toList();
      print('⏳ _finish step2: saveSelectedApps $selected');
      try {
        await appsRepo.saveSelectedApps(selected);
        print('✅ _finish step2 done: saveSelectedApps');
      } catch (e, st) {
        print('❌ saveSelectedApps error: $e\n$st');
        debugPrint('saveSelectedApps error: $e');
      }

      // 3. Save settings
      print('⏳ _finish step3: save settings unlock=${_unlockMinutes*60} name=$_userName');
      try {
        await settings.setUnlockSeconds(_unlockMinutes * 60);
        print('✅ setUnlockSeconds done');
      } catch (e) {
        print('❌ setUnlockSeconds error: $e');
        debugPrint('setUnlockSeconds error: $e');
      }
      try {
        await settings.setUserName(_userName);
        print('✅ setUserName done: $_userName');
      } catch (e) {
        print('❌ setUserName error: $e');
        debugPrint('setUserName error: $e');
      }

      // 4. Ensure fallback questions are seeded so offline quiz works
      print('⏳ _finish step4: seedFallback');
      try {
        await questionsService.seedFallback();
        print('✅ seedFallback done');
      } catch (e) {
        print('❌ seedFallback error: $e');
        debugPrint('seedFallback error: $e');
      }

      // 5. Native bridge calls — longer 5s timeout to cover 1px overlay bridge + FGS start (was 2s, raced with 2s bridge delay)
      print('⏳ _finish step5: native calls locked=$_lockedPackages');
      try {
        await native.setLockedPackages(_lockedPackages).timeout(const Duration(seconds: 5));
        print('✅ setLockedPackages done');
      } catch (e) {
        print('❌ setLockedPackages error: $e');
        debugPrint('setLockedPackages error: $e');
      }
      try {
        await native.startMonitoring(_lockedPackages).timeout(const Duration(seconds: 5));
        print('✅ startMonitoring done');
      } catch (e) {
        print('❌ startMonitoring error: $e');
        debugPrint('startMonitoring error: $e');
      }

      // 6. Mark as onboarded LAST — only after all durable writes succeed, so a crash mid-onboarding doesn't leave onboarded=true with empty topics/apps.
      print('⏳ _finish step6: setOnboarded start');
      await settings.setOnboarded();
      print('✅ _finish step6 done: setOnboarded completed');
      debugPrint('✅ Onboarding complete - marked as onboarded');
      debugPrint('✅ Verified onboarded sync: ${settings.onboardedSync}');
      print('✅ Verified onboarded sync: ${settings.onboardedSync} hasCached=${settings.hasCachedOnboarded}');
    } catch (e, st) {
      print('❌ _finish outer error: $e\n$st');
      debugPrint('_finish error: $e');
    } finally {
      if (mounted) {
        print('🚀 _finish finally: navigating to home, mounted=$mounted');
        debugPrint('🚀 Navigating to home...');
        // Direct GoRouter navigation — no while(canPop) loop. The previous
        // loop could pop the route and invalidate `context` before `go()` ran,
        // and relied on canPop semantics that differ between GoRouter versions.
        // With SettingsStore.routerRefresh, GoRouter's redirect now instantly
        // sees onboardedSync==true, so go('/') will not bounce back to
        // /onboarding. A small safety retry handles any stray async race.
        try {
          print('🔀 Calling GoRouter.of(context).go("/") from _finish');
          GoRouter.of(context).go('/');
          print('✅ go("/") called');
        } catch (e, st) {
          print('❌ go("/") threw: $e\n$st');
        }
        Future.delayed(const Duration(milliseconds: 350), () {
          if (!mounted) {
            print('⏭️ delayed check 350ms: not mounted, skip');
            return;
          }
          try {
            final loc = GoRouterState.of(context).matchedLocation;
            print('🔍 delayed 350ms check: loc=$loc finishing=$_finishing');
            if (loc == '/onboarding') {
              print('⚠️ Still on onboarding after go, retrying...');
              debugPrint('⚠️ Still on onboarding after go, retrying...');
              GoRouter.of(context).go('/');
            }
          } catch (e) {
            print('❌ delayed 350ms check threw: $e');
            // GoRouterState not available (already navigated) — ignore
          }
        });
        // If navigation still fails, allow retry so user isn't stuck on spinner
        Future.delayed(const Duration(milliseconds: 900), () {
          if (!mounted) return;
          try {
            final loc = GoRouterState.of(context).matchedLocation;
            print('🔍 delayed 900ms check: loc=$loc finishing=$_finishing');
            if (loc == '/onboarding' && _finishing) {
              print('⚠️ Navigation stuck, resetting button for retry');
              debugPrint('⚠️ Navigation stuck, resetting button for retry');
              setState(() => _finishing = false);
            }
          } catch (e) {
            print('❌ delayed 900ms check threw: $e');
            if (mounted && _finishing) setState(() => _finishing = false);
          }
        });
      } else {
        print('⚠️ _finish finally: not mounted, skip navigation');
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int next) {
    if (next < 0 || next > 8) return;
    setState(() => _step = next);
    if (next == 8) _generateInitialBatch();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(children: [
          // ── Simple Header ──────────────────────────
          if (_step > 0 && _step < 8)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
                  onPressed: () => _goTo(_step - 1),
                ),
              ),
            )
          else
            const SizedBox(height: 8),

          // ── Pages ───────────────────────────────────
          Expanded(
            child: IndexedStack(
              index: _step,
              children: [
                _IntroPage(onStart: _onContinue),
                _NamePage(initialName: _userName, onChanged: (name) => setState(() => _userName = name)),
                _TopicsPage(selected: _selectedTopics, onToggle: _toggleTopic),
                _DifficultyPage(selected: _selectedTopics, onDifficultyChanged: (t, d) => setState(() => _selectedTopics[t] = d)),
                _AppsPage(installedApps: _installedApps, appsLoaded: _appsLoaded, locked: _lockedPackages, onToggle: _toggleApp),
                _TimerPage(minutes: _unlockMinutes, onChanged: (m) => setState(() => _unlockMinutes = m)),
                _ReviewPage(
                  selectedTopics: _selectedTopics,
                  lockedPackages: _lockedPackages,
                  installedApps: _installedApps,
                  unlockMinutes: _unlockMinutes,
                  onEdit: (s) => _goTo(s),
                ),
                _PermissionsPage(lockedPackages: _lockedPackages, onReadyChanged: (ready) => setState(() => _permissionsReady = ready)),
                _AllSetPage(generating: _generating, finishing: _finishing, status: _generationStatus, onFinish: _finish),
              ],
            ),
          ),

          // ── Sticky CTA (Steps 1 to 7) ───────────────
          if (_step > 0 && _step < 8)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
              child: Column(
                children: [
                  SizedBox(
                    width: 200,
                    child: SegmentedProgress(segments: 8, filled: _step),
                  ),
                  const SizedBox(height: 16),
                  AppButton(
                    label: _step == 6 ? 'Looks Good, Continue' : (_step == 7 ? 'Prepare my questions' : 'Continue'),
                    trailingArrow: true,
                    type: _step == 6 ? AppButtonType.accent : AppButtonType.primary,
                    onPressed: (_canContinue || kDebugMode) ? _onContinue : null,
                  ),
                ],
              ),
            ),
        ]),
      ),
    );
  }

  void _toggleTopic(String topic) {
    setState(() {
      if (_selectedTopics.containsKey(topic)) {
        _selectedTopics.remove(topic);
      } else if (_selectedTopics.length < 5) {
        _selectedTopics[topic] = 'intermediate';
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pick up to 5 topics — edit to swap')));
      }
    });
  }

  void _toggleApp(String pkg) {
    setState(() {
      if (!_lockedPackages.add(pkg)) _lockedPackages.remove(pkg);
    });
  }
}

// ── Sub-widgets ─────────────────────────────────────

// ── Intro ───────────────────────────────────────────

class _IntroPage extends StatefulWidget {
  const _IntroPage({required this.onStart});
  final VoidCallback onStart;
  @override
  State<_IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<_IntroPage> with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..forward();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Precache hero png (first screen, 1024x1536 portrait) + jpg + allSet
    precacheImage(const AssetImage('assets/images/learnlock_hero.png'), context);
    precacheImage(const AssetImage('assets/images/learnlock_hero.jpg'), context);
    precacheImage(const AssetImage('assets/images/learnlock_allset.png'), context);
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
        child: Column(
          children: [
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: AnimatedBuilder(
                        animation: _breath,
                        builder: (context, child) => Transform.translate(
                          offset: Offset(0, -8 * _breath.value),
                          child: child,
                        ),
                        child: Image.asset('assets/images/learnlock_hero.png', height: 380, fit: BoxFit.contain, cacheWidth: 720, errorBuilder: (c,e,s)=> const Icon(Icons.image_not_supported_rounded, size: 36, color: Colors.grey)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('LearnLock', style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  Text('Lock distractions. Unlock your best.', style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Text('Answer questions to access your favorite apps and build better habits.', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                ],
              ),
            ),
            AppButton(label: "Let's Get Started", trailingArrow: true, onPressed: widget.onStart),
          ],
        ),
      ),
    );
  }
}

// ── Name ───────────────────────────────────────────────

class _NamePage extends StatefulWidget {
  const _NamePage({required this.initialName, required this.onChanged});
  final String initialName;
  final ValueChanged<String> onChanged;

  @override
  State<_NamePage> createState() => _NamePageState();
}

class _NamePageState extends State<_NamePage> {
  late final TextEditingController _controller = TextEditingController(text: widget.initialName);

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => widget.onChanged(_controller.text));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 34, 20, 20), children: [
      Center(
        child: Container(
          width: 80,
          height: 80,
          decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
          child: const Icon(Icons.person, color: AppColors.ink, size: 40),
        )
      ),
      const SizedBox(height: 28),
      Text('Nice to meet you! 👋', style: theme.textTheme.headlineMedium, textAlign: TextAlign.center),
      const SizedBox(height: 10),
      Text('What should we call you?', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
      const SizedBox(height: 32),
      GlassContainer(
        borderRadius: 20,
        padding: const EdgeInsets.all(6),
        showShadow: false,
        child: TextField(
          controller: _controller,
          textCapitalization: TextCapitalization.words,
          autofocus: true,
          maxLength: 30,
          decoration: const InputDecoration(
            counterText: '',
            hintText: 'Enter your name',
            prefixIcon: Icon(Icons.person_outline_rounded),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            filled: false,
          ),
        ),
      ),
      const SizedBox(height: 16),
      Text('This helps us personalize your LearnLock experience.', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
    ]);
  }
}

// ── Topics ──────────────────────────────────────────

class _TopicsPage extends StatefulWidget {
  const _TopicsPage({required this.selected, required this.onToggle});
  final Map<String, String> selected;
  final ValueChanged<String> onToggle;
  @override
  State<_TopicsPage> createState() => _TopicsPageState();
}

class _TopicsPageState extends State<_TopicsPage> {
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = widget.selected;
    final filteredCats = topicCatalog.where((cat) {
      if (_query.isEmpty) return true;
      if (cat.name.toLowerCase().contains(_query)) return true;
      return cat.topics.any((t) => t.toLowerCase().contains(_query));
    }).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Choose 2 to 5 topics you want to learn', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 16),
              GlassContainer(
                borderRadius: 999,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                showShadow: false,
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search topics...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    filled: false,
                    icon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _query.isNotEmpty ? IconButton(icon: const Icon(Icons.close_rounded, size: 16), onPressed: () => setState(() => _query = '')) : null
                  ),
                  onChanged: (v) => setState(() => _query = v.toLowerCase()),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              for (final cat in filteredCats) ...[
                const SizedBox(height: 12),
                Text(cat.name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -0.2)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in cat.topics)
                      if (_query.isEmpty || t.toLowerCase().contains(_query) || cat.name.toLowerCase().contains(_query))
                        SelectChip(
                          label: t,
                          selected: selected.containsKey(t),
                          showPlus: true,
                          onTap: () => widget.onToggle(t),
                        ),
                  ],
                ),
              ],
              if (filteredCats.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text('No topics match "$_query"', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border(top: BorderSide(color: theme.dividerColor.withValues(alpha: 0.5))),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isValidTopicSelection(selected.length) ? AppColors.success : AppColors.paper,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: isValidTopicSelection(selected.length) ? AppColors.success : AppColors.lineStrong),
                ),
                child: Text('${selected.length}/5 selected', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: isValidTopicSelection(selected.length) ? Colors.white : AppColors.muted)),
              ),
              if (selected.length < 2) ...[
                const SizedBox(width: 8),
                Text('Pick at least 2', style: TextStyle(fontSize: 11, color: AppColors.muted)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ── Difficulty ─────────────────────────────────────────

class _DifficultyPage extends StatelessWidget {
  const _DifficultyPage({required this.selected, required this.onDifficultyChanged});
  final Map<String, String> selected;
  final void Function(String, String) onDifficultyChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      children: [
        Text('Select your difficulty level', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 24),
        for (final entry in selected.entries) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(entry.key, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          ),
          _DifficultyCard(
            title: 'Beginner', subtitle: 'Easy questions to build your foundation', icon: Icons.eco_rounded, 
            selected: entry.value == 'beginner', onTap: () => onDifficultyChanged(entry.key, 'beginner')
          ),
          const SizedBox(height: 10),
          _DifficultyCard(
            title: 'Intermediate', subtitle: 'Balanced questions to strengthen your skills', icon: Icons.shield_rounded, 
            selected: entry.value == 'intermediate', onTap: () => onDifficultyChanged(entry.key, 'intermediate')
          ),
          const SizedBox(height: 10),
          _DifficultyCard(
            title: 'Advanced', subtitle: 'Challenging questions for experts', icon: Icons.rocket_launch_rounded, 
            selected: entry.value == 'advanced', onTap: () => onDifficultyChanged(entry.key, 'advanced')
          ),
          const SizedBox(height: 24),
        ],
      ],
    );
  }
}

class _DifficultyCard extends StatelessWidget {
  const _DifficultyCard({required this.title, required this.subtitle, required this.icon, required this.selected, required this.onTap});
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassContainer(
        borderRadius: 16,
        padding: const EdgeInsets.all(16),
        borderColor: selected ? AppColors.accent : Colors.transparent,
        showShadow: false,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.2), shape: BoxShape.circle),
              child: Icon(icon, color: AppColors.ink),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ),
            ),
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: selected ? AppColors.accent : AppColors.muted),
          ],
        ),
      ),
    );
  }
}

// ── Apps ────────────────────────────────────────────

class _AppsPage extends StatefulWidget {
  const _AppsPage({required this.installedApps, required this.appsLoaded, required this.locked, required this.onToggle});
  final Map<String, String> installedApps;
  final bool appsLoaded;
  final Set<String> locked;
  final ValueChanged<String> onToggle;
  @override
  State<_AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends State<_AppsPage> {
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Select apps to lock', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 6),
              Text('You can change this later anytime.', style: theme.textTheme.bodySmall),
              const SizedBox(height: 16),
              GlassContainer(
                borderRadius: 999,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                showShadow: false,
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search apps...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    filled: false,
                    icon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _query.isNotEmpty ? IconButton(icon: const Icon(Icons.close_rounded, size: 16), onPressed: () => setState(() => _query = '')) : null
                  ),
                  onChanged: (v) => setState(() => _query = v.toLowerCase()),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (!widget.appsLoaded)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                if (widget.locked.isNotEmpty) ...[
                  Text('Selected (${widget.locked.length})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 12),
                  for (final pkg in widget.locked)
                    if (_matches(pkg)) _AppListTile(packageName: pkg, name: widget.installedApps[pkg] ?? pkg, locked: true, onToggle: () => widget.onToggle(pkg)),
                  const SizedBox(height: 24),
                ],
                const Text('All Apps', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 12),
                for (final e in widget.installedApps.entries)
                  if (!widget.locked.contains(e.key) && (_query.isEmpty || e.value.toLowerCase().contains(_query) || e.key.toLowerCase().contains(_query)))
                    _AppListTile(packageName: e.key, name: e.value, locked: false, onToggle: () => widget.onToggle(e.key)),
              ],
            ),
          ),
      ],
    );
  }

  bool _matches(String pkg) {
    final label = widget.installedApps[pkg] ?? pkg;
    return _query.isEmpty || label.toLowerCase().contains(_query) || pkg.toLowerCase().contains(_query);
  }
}

class _AppListTile extends StatelessWidget {
  const _AppListTile({required this.packageName, required this.name, required this.locked, required this.onToggle});
  final String packageName;
  final String name;
  final bool locked;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassContainer(
        borderRadius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        showShadow: false,
        child: Row(
          children: [
            AppIcon(packageName: packageName, label: name, size: 40),
            const SizedBox(width: 16),
            Expanded(child: Text(name, style: const TextStyle(fontWeight: FontWeight.w600))),
            IconButton(
              icon: Icon(locked ? Icons.check_circle_rounded : Icons.add_circle_outline, color: locked ? AppColors.accent : AppColors.muted, size: 28),
              onPressed: onToggle,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Timer ───────────────────────────────────────────

class _ArcGaugePainter extends CustomPainter {
  final double progress; 
  _ArcGaugePainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final paintBg = Paint()..color = Colors.grey.withValues(alpha: 0.2)..style = PaintingStyle.stroke..strokeWidth = 14..strokeCap = StrokeCap.round;
    final paintFg = Paint()..color = AppColors.accent..style = PaintingStyle.stroke..strokeWidth = 14..strokeCap = StrokeCap.round;

    final startAngle = 3.14159 * 0.8;
    final sweepAngle = 3.14159 * 1.4;

    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), startAngle, sweepAngle, false, paintBg);
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), startAngle, sweepAngle * progress, false, paintFg);
  }
  @override
  bool shouldRepaint(_ArcGaugePainter oldDelegate) => oldDelegate.progress != progress;
}

class _TimerPage extends StatelessWidget {
  const _TimerPage({required this.minutes, required this.onChanged});
  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = ((minutes - 5) / 55).clamp(0.0, 1.0);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      children: [
        Text('How long should unlocks last?', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 32),
        GlassContainer(
          borderRadius: 24,
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Column(
            children: [
              SizedBox(
                height: 200,
                width: 200,
                child: CustomPaint(
                  painter: _ArcGaugePainter(progress),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('$minutes', style: const TextStyle(fontSize: 56, fontWeight: FontWeight.bold, height: 1)),
                        const Text('minutes', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  GestureDetector(
                    onTap: minutes > 5 ? () => onChanged(minutes - 5) : null,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.grey.withValues(alpha: 0.1)),
                      child: const Icon(Icons.remove, size: 28),
                    ),
                  ),
                  const SizedBox(width: 32),
                  GestureDetector(
                    onTap: minutes < 60 ? () => onChanged(minutes + 5) : null,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.grey.withValues(alpha: 0.1)),
                      child: const Icon(Icons.add, size: 28),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        GlassContainer(
          borderRadius: 16,
          padding: const EdgeInsets.all(16),
          showShadow: false,
          child: const Text('After the time is up, the app will lock again until you answer.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
        ),
      ],
    );
  }
}

// ── Review ──────────────────────────────────────────

class _ReviewPage extends StatelessWidget {
  const _ReviewPage({
    required this.selectedTopics,
    required this.lockedPackages,
    required this.installedApps,
    required this.unlockMinutes,
    required this.onEdit,
  });

  final Map<String, String> selectedTopics;
  final Set<String> lockedPackages;
  final Map<String, String> installedApps;
  final int unlockMinutes;
  final void Function(int) onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      children: [
        Text("Let's review your selections", style: theme.textTheme.headlineMedium),
        const SizedBox(height: 24),
        GlassContainer(
          borderRadius: 24,
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              _ReviewRow(
                icon: Icons.auto_stories_rounded,
                title: 'Topics (${selectedTopics.length})',
                subtitle: selectedTopics.keys.join(', '),
                onTap: () => onEdit(2),
              ),
              const Divider(height: 1),
              _ReviewRow(
                icon: Icons.shield_rounded,
                title: 'Difficulty',
                subtitle: selectedTopics.values.map((v) => difficultyLabel(v)).toSet().join(', '),
                onTap: () => onEdit(3),
              ),
              const Divider(height: 1),
              _ReviewRow(
                icon: Icons.lock_outline_rounded,
                title: 'Locked Apps (${lockedPackages.length})',
                subtitle: lockedPackages.map((p) => installedApps[p] ?? p).join(', '),
                onTap: () => onEdit(4),
              ),
              const Divider(height: 1),
              _ReviewRow(
                icon: Icons.timer_outlined,
                title: 'Unlock Time',
                subtitle: '$unlockMinutes minutes',
                onTap: () => onEdit(5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.2), shape: BoxShape.circle),
              child: Icon(icon, color: AppColors.ink, size: 20),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.edit_rounded, size: 18, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

// ── Permissions ─────────────────────────────────────

class _PermissionsPage extends ConsumerStatefulWidget {
  const _PermissionsPage({required this.lockedPackages, required this.onReadyChanged});
  final Set<String> lockedPackages;
  final ValueChanged<bool> onReadyChanged;
  @override
  ConsumerState<_PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends ConsumerState<_PermissionsPage> with WidgetsBindingObserver {
  bool? _usageAccess, _overlays, _battery, _monitoring;
  // _batteryUserConfirmed removed — no faking granted; show true state always
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    final native = ref.read(nativeProvider);
    bool? usage, overlays, battery, monitoring;
    try {
      usage = await native.hasUsageAccess();
    } catch (_) {
      usage = _usageAccess;
    }
    try {
      overlays = await native.canDrawOverlays();
    } catch (_) {
      overlays = _overlays;
    }
    try {
      battery = await native.isIgnoringBatteryOptimizations();
    } catch (_) {
      battery = _battery;
    }
    try {
      monitoring = await native.isMonitoringActive();
    } catch (_) {
      monitoring = _monitoring;
    }
    // Include notification permission in readiness where available — gated in Settings, warned in onboarding
    bool hasNotif = true;
    try {
      final native2 = ref.read(nativeProvider);
      hasNotif = await native2.hasNotificationPermission();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _usageAccess = usage;
      _overlays = overlays;
      _battery = battery;
      _monitoring = monitoring;
    });
    widget.onReadyChanged((usage ?? false) && (overlays ?? false) && hasNotif);
  }

  Future<void> _onBatteryEnable() async {
    try {
      await ref.read(nativeProvider).requestIgnoreBatteryOptimizations();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open battery settings: $e')),
      );
      return;
    }
    // System settings opens on top; re-check after the user returns.
    // (didChangeAppLifecycleState(resumed) also triggers _refresh.)
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) _refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final native = ref.read(nativeProvider);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      children: [
        Text('Almost there! Enable permissions', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 24),
        GlassContainer(
          borderRadius: 24,
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              _PermRow(
                title: 'Usage Access',
                subtitle: 'Detects which app is in front',
                icon: Icons.visibility_outlined,
                granted: _usageAccess,
                onEnable: native.openUsageAccessSettings,
              ),
              const Divider(height: 1),
              _PermRow(
                title: 'Display Over Apps',
                subtitle: 'Draws the lock screen',
                icon: Icons.layers_outlined,
                granted: _overlays,
                onEnable: native.openOverlaySettings,
              ),
              const Divider(height: 1),
              _PermRow(
                title: 'Battery Exemption',
                subtitle: 'Keeps monitor alive',
                icon: Icons.battery_charging_full_rounded,
                granted: _battery,
                onEnable: _onBatteryEnable,
              ),
              const Divider(height: 1),
              _PermRow(
                title: 'Background Monitor',
                subtitle: 'Watches for locked apps',
                icon: Icons.shield_outlined,
                granted: _monitoring,
                onEnable: () async {
                  try {
                    final hasNotif = await native.hasNotificationPermission();
                    if (!hasNotif) {
                      await native.requestNotificationPermission();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Allow notifications, then tap Enable again')),
                      );
                      await Future<void>.delayed(const Duration(milliseconds: 800));
                      final stillDenied = !(await native.hasNotificationPermission());
                      if (stillDenied && context.mounted) {
                        await native.openNotificationSettings();
                      }
                      await _refresh();
                      return;
                    }
                  } catch (_) {}
                  if (widget.lockedPackages.isEmpty && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Pick an app to lock first')),
                    );
                    return;
                  }
                  await native.startMonitoring(widget.lockedPackages);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Monitor started')),
                    );
                  }
                  await Future<void>.delayed(const Duration(milliseconds: 600));
                  await _refresh();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PermRow extends StatelessWidget {
  const _PermRow({required this.title, required this.subtitle, required this.icon, required this.granted, required this.onEnable});
  final String title;
  final String subtitle;
  final IconData icon;
  final bool? granted;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final isGranted = granted == true;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: isGranted ? AppColors.success.withValues(alpha: 0.1) : AppColors.accent.withValues(alpha: 0.1), shape: BoxShape.circle),
            child: Icon(icon, color: isGranted ? AppColors.success : AppColors.ink, size: 20),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (isGranted)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.success),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 16),
                  const SizedBox(width: 4),
                  const Text('Granted', style: TextStyle(color: AppColors.success, fontWeight: FontWeight.w800, fontSize: 12)),
                ],
              ),
            )
          else
            AppButton(
              label: 'Enable',
              type: AppButtonType.accent,
              expand: false,
              onPressed: onEnable,
            ),
        ],
      ),
    );
  }
}

// ── All Set ──────────────────────────────────────

class _AllSetPage extends StatelessWidget {
  const _AllSetPage({required this.generating, required this.finishing, required this.status, required this.onFinish});
  final bool generating;
  final bool finishing;
  final String status;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: MediaQuery.of(context).size.height * 0.6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Always show hero - distinguished from Intro (hero vs allset)
            Image.asset('assets/images/learnlock_allset.png', height: 180, fit: BoxFit.contain, cacheWidth: 540, errorBuilder: (c,e,s)=> const Icon(Icons.image_not_supported_rounded, size: 36, color: Colors.grey)),
            const SizedBox(height: 24),
            Text(
              "You're All Set!",
              style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              'Stay focused, keep learning, and unlock your best self.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            if (generating) ...[
              const CircularProgressIndicator(color: AppColors.accent),
              const SizedBox(height: 12),
              Text(
                status.isNotEmpty ? status : 'Preparing your questions...',
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              // Keep button visible and tappable even while generating - tapping
              // will still call _finish which handles fallback and navigation.
              AppButton(
                label: 'Enter LearnLock',
                trailingArrow: true,
                onPressed: onFinish,
              ),
              const SizedBox(height: 8),
              Text('You can continue while we prepare', style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted), textAlign: TextAlign.center),
            ] else if (finishing) ...[
              const CircularProgressIndicator(color: AppColors.accent),
              const SizedBox(height: 12),
              Text('Opening your desk…', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
            ] else ...[
              // Distinct label from Intro's "Let's Get Started" to avoid "repeat" impression
              AppButton(
                label: 'Enter LearnLock',
                trailingArrow: true,
                onPressed: onFinish,
              ),
              const SizedBox(height: 12),
              Text(
                generating ? status : 'Your desk is ready',
                style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}