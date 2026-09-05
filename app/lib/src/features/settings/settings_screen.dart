import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/providers.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/glass_container.dart';
import '../../core/widgets/section_header.dart';
import '../questions/domain/quiz_question.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.onManageApps});
  final VoidCallback? onManageApps;
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> with WidgetsBindingObserver {
  bool? _usageAccess, _overlays, _battery, _monitoring;
  int _unlockMinutes = 15;
  bool _debugMode = false;
  String _backendUrl = '';
  List<TopicSelection> _topics = [];

  bool _showAbout = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    final native = ref.read(nativeProvider);
    final settings = ref.read(settingsStoreProvider);
    final topicsRepo = ref.read(questionsRepoProvider);
    bool? usage, overlays, battery, monitoring;
    int? unlockSeconds;
    bool? debugMode;
    String? backendUrl;
    List<TopicSelection>? topics;
    try { usage = await native.hasUsageAccess(); } catch (_) { usage = _usageAccess; }
    try { overlays = await native.canDrawOverlays(); } catch (_) { overlays = _overlays; }
    try { battery = await native.isIgnoringBatteryOptimizations(); } catch (_) { battery = _battery; }
    try { monitoring = await native.isMonitoringActive(); } catch (_) { monitoring = _monitoring; }
    try { unlockSeconds = await settings.unlockSeconds(); } catch (_) { unlockSeconds = _unlockMinutes * 60; }
    try { debugMode = await settings.debugMode(); } catch (_) { debugMode = _debugMode; }
    try { backendUrl = await settings.backendUrl(); } catch (_) { backendUrl = _backendUrl; }
    try { topics = await topicsRepo.loadTopics(); } catch (_) { topics = _topics; }
    if (!mounted) return;
    setState(() {
      _usageAccess = usage; _overlays = overlays; _battery = battery; _monitoring = monitoring;
      _unlockMinutes = ((unlockSeconds ?? 900) / 60).round();
      _debugMode = debugMode ?? false; _backendUrl = backendUrl ?? ''; _topics = topics ?? [];
    });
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
    // (didChangeAppLifecycleState(resumed) also triggers _load.)
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) _load();
    });
  }

  Future<void> _editTimer() async {
    var minutes = _unlockMinutes;
    if (minutes < 2) minutes = 2;
    if (minutes > 90) minutes = 90;
    const presets = [5, 10, 15, 20, 30, 45, 60];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(builder: (context, setSheet) {
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.lineStrong, borderRadius: BorderRadius.circular(999))),
            const SizedBox(height: 16),
            Row(children: [
              Container(padding: const EdgeInsets.all(9), decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.ink, width: 1.2)), child: const Icon(Icons.timer_outlined, size: 16, color: AppColors.ink)),
              const SizedBox(width: 10),
              Text('Unlock timer', style: Theme.of(context).textTheme.titleLarge),
              const Spacer(),
              Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(999)), child: Text('$minutes min', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white))),
            ]),
            const SizedBox(height: 14),
            if (minutes == 2) GlassContainer(borderRadius: 12, padding: const EdgeInsets.all(10), color: AppColors.successSoft, borderColor: AppColors.success.withValues(alpha: 0.3), showShadow: false, child: Row(children: [const Icon(Icons.bug_report_rounded, size: 14, color: AppColors.success), const SizedBox(width: 8), Expanded(child: Text('Debug 2 min quick test', style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: AppColors.success)))])),
            const SizedBox(height: 10),
            // Presets
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in presets)
                GestureDetector(
                  onTap: () => setSheet(() => minutes = p),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(color: minutes == p ? AppColors.ink : AppColors.paper, borderRadius: BorderRadius.circular(999), border: Border.all(color: minutes == p ? AppColors.ink : AppColors.lineStrong, width: 1.3), boxShadow: minutes == p ? [BoxShadow(color: AppColors.ink, offset: const Offset(2, 2), blurRadius: 0)] : null),
                    child: Text('$p min', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: minutes == p ? Colors.white : AppColors.ink)),
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            Slider(value: minutes.toDouble().clamp(2, 90), min: 2, max: 90, divisions: 88, label: '$minutes min', onChanged: (v) => setSheet(() => minutes = v.round())),
            const SizedBox(height: 12),
            TextButton.icon(onPressed: () => setSheet(() => minutes = 2), icon: const Icon(Icons.bug_report_outlined, size: 16), label: const Text('Set debug 2 min')),
            const SizedBox(height: 8),
            AppButton(label: 'Save timer', onPressed: () async {
              await ref.read(settingsStoreProvider).setUnlockSeconds(minutes * 60);
              if (context.mounted) Navigator.of(context).pop();
            }),
          ]),
        );
      }),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    try {
      final theme = Theme.of(context);
      final isDark = theme.brightness == Brightness.dark;
      final settings = ref.read(settingsStoreProvider);
      final themeMode = ref.watch(themeModeProvider);

      String themeStr = 'System';
      if (themeMode == ThemeMode.light) themeStr = 'Light';
      if (themeMode == ThemeMode.dark) themeStr = 'Dark';

      return ListView(padding: const EdgeInsets.fromLTRB(16, 24, 16, 100), children: [
      // Header area
      Row(
        children: [
          Icon(Icons.shield_outlined, size: 24, color: AppColors.inkFor(isDark)),
          const SizedBox(width: 8),
          Text('Settings', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.inkFor(isDark))),
        ]
      ),
      const SizedBox(height: 4),
      Text('Customize LearnLock to fit your needs.', style: TextStyle(fontSize: 14, color: AppColors.mutedFor(isDark))),
      const SizedBox(height: 24),

      // Section 1: General
      SectionHeader(title: 'General'),
      const SizedBox(height: 10),
      GlassContainer(
        borderRadius: 18,
        showShadow: false,
        child: Column(children: [
          _SettingsRow(
            icon: Icons.brightness_auto_rounded,
            title: 'Theme',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(themeStr, style: TextStyle(fontSize: 14, color: AppColors.mutedFor(isDark))),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.mutedFor(isDark)),
              ],
            ),
            onTap: () {
              final nextMode = themeMode == ThemeMode.system ? ThemeMode.light : (themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.system);
              ref.read(themeModeProvider.notifier).set(nextMode);
              settings.setThemeMode(nextMode);
            },
          ),
          Divider(height: 1, color: isDark ? AppColors.lineDark : AppColors.line),
          _SettingsRow(
            icon: Icons.timer_outlined,
            title: 'Focus Time',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$_unlockMinutes min', style: TextStyle(fontSize: 14, color: AppColors.mutedFor(isDark))),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.mutedFor(isDark)),
              ],
            ),
            onTap: _editTimer,
          ),
          Divider(height: 1, color: isDark ? AppColors.lineDark : AppColors.line),
          _SettingsRow(
            icon: Icons.language_rounded,
            title: 'Language',
            trailing: Text('English', style: TextStyle(fontSize: 14, color: AppColors.mutedFor(isDark))),
          ),

        ]),
      ),
      const SizedBox(height: 24),

      // Section 2: Topics
      SectionHeader(title: 'Topics'),
      const SizedBox(height: 10),
      GlassContainer(
        borderRadius: 18,
        showShadow: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SettingsRow(
              icon: Icons.category_rounded,
              title: 'Manage Topics',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${_topics.length} Selected', style: TextStyle(fontSize: 14, color: AppColors.mutedFor(isDark))),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.mutedFor(isDark)),
                ],
              ),
              onTap: () async {
                final changed = await context.push<bool>('/settings/topics');
                if (changed == true && mounted) _load();
              },
            ),
            if (_topics.isNotEmpty) ...[
              Divider(height: 1, color: isDark ? AppColors.lineDark : AppColors.line),
              Padding(
                padding: const EdgeInsets.all(12),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _topics.map((t) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.paperMutedDark : AppColors.paperMuted,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isDark ? AppColors.lineDark : AppColors.lineStrong),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(t.name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.inkFor(isDark))),
                            const SizedBox(height: 2),
                            Text(t.difficulty.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.accentDeep)),
                          ],
                        ),
                      ),
                    )).toList(),
                  ),
                ),
              ),
            ]
          ],
        ),
      ),
      const SizedBox(height: 24),

      // Section 3: Permissions
      SectionHeader(title: 'Permissions & Access'),
      const SizedBox(height: 10),
      GlassContainer(
        borderRadius: 18,
        showShadow: false,
        child: Column(children: [
          _PermRow(
            icon: Icons.data_usage_rounded,
            title: 'Usage Access',
            granted: _usageAccess,
            onEnable: ref.read(nativeProvider).openUsageAccessSettings,
          ),
          Divider(height: 1, color: isDark ? AppColors.lineDark : AppColors.line),
          _PermRow(
            icon: Icons.layers_rounded,
            title: 'Display Over Other Apps',
            granted: _overlays,
            onEnable: ref.read(nativeProvider).openOverlaySettings,
          ),
          Divider(height: 1, color: isDark ? AppColors.lineDark : AppColors.line),
          _PermRow(
            icon: Icons.battery_charging_full_rounded,
            title: 'Battery Optimization',
            granted: _battery,
            onEnable: _onBatteryEnable,
          ),
          Divider(height: 1, color: isDark ? AppColors.lineDark : AppColors.line),
          _PermRow(
            icon: Icons.monitor_heart_rounded,
            title: 'Foreground Service',
            granted: _monitoring,
            onEnable: () async {
              final native = ref.read(nativeProvider);
              // Android 13+ needs POST_NOTIFICATIONS for the FGS notification to be visible.
              // Without it, importance=NONE and numPostedByApp stays 0 (Xiaomi block).
              try {
                final hasNotif = await native.hasNotificationPermission();
                if (!hasNotif) {
                  await native.requestNotificationPermission();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Allow notifications, then tap Enable again')),
                  );
                  // Give system dialog time, then open settings as fallback if still denied
                  await Future<void>.delayed(const Duration(milliseconds: 800));
                  final stillDenied = !(await native.hasNotificationPermission());
                  if (stillDenied && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Opening notification settings…')),
                    );
                    await native.openNotificationSettings();
                  }
                  await _load();
                  return;
                }
              } catch (_) {}
              final repo = ref.read(appsRepoProvider);
              final pkgs = await repo.lockedPackages();
              if (pkgs.isEmpty && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Pick at least one app to lock first')),
                );
                return;
              }
              await native.startMonitoring(pkgs);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Monitor started for ${pkgs.length} app(s)')),
              );
              await Future<void>.delayed(const Duration(milliseconds: 600));
              await _load();
            },
            grantedText: 'Running',
          ),
        ]),
      ),
      const SizedBox(height: 24),

      // Section 4: About
      SectionHeader(title: 'About LearnLock'),
      const SizedBox(height: 10),
      GlassContainer(
        borderRadius: 18,
        showShadow: false,
        child: Column(children: [
          _SettingsRow(
            icon: Icons.info_outline_rounded,
            title: 'How LearnLock Works',
            trailing: Icon(_showAbout ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: AppColors.mutedFor(isDark)),
            onTap: () => setState(() => _showAbout = !_showAbout),
          ),
          if (_showAbout)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LearnLock replaces mindless scrolling with micro-learning. Pick distracting apps, set a focus timer, and answer a short MCQ to unlock — build habits, not streaks.',
                    style: TextStyle(fontSize: 13, height: 1.6, color: AppColors.inkFor(isDark), fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 14),
                  _HowRow(
                    icon: Icons.visibility_rounded,
                    title: '1. Detects the foreground app',
                    subtitle: 'A persistent foreground service (specialUse) checks the active app ~every 900 ms via UsageStatsManager. Only your selected locked apps trigger the gate.',
                    isDark: isDark,
                  ),
                  const SizedBox(height: 12),
                  _HowRow(
                    icon: Icons.quiz_rounded,
                    title: '2. Quiz gate from local desk',
                    subtitle: 'The lock shows a random unused question from your topics — read from SQLite, never from the network on the lock screen. Cached papers work fully offline.',
                    isDark: isDark,
                  ),
                  const SizedBox(height: 12),
                  _HowRow(
                    icon: Icons.timer_rounded,
                    title: '3. Timed unlock',
                    subtitle: 'Correct answer → timed unlock (your Focus Time, default 15 min; debug 2 min). Wrong → one retry; two fails → 5 min emergency pass or quit to home. Every event is logged locally.',
                    isDark: isDark,
                  ),
                  const SizedBox(height: 12),
                  _HowRow(
                    icon: Icons.auto_graph_rounded,
                    title: '4. Learns quietly',
                    subtitle: 'Stats stay on-device (accuracy, topic performance, emergency count). When papers run low (<15), the app refills silently in the background and re-checks on every resume.',
                    isDark: isDark,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.lock_rounded, size: 14, color: AppColors.ink),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Privacy: no cloud DB, no auth in MVP. AI keys live only on the backend; analytics never leaves your device.',
                            style: TextStyle(fontSize: 11.5, height: 1.5, fontWeight: FontWeight.w700, color: AppColors.inkFor(isDark)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ]),
      ),
      const SizedBox(height: 24),

      // Section 5: Backend
      SectionHeader(title: 'Backend'),
      const SizedBox(height: 10),
      GlassContainer(
        borderRadius: 18,
        showShadow: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                leading: Icon(Icons.cloud_outlined, size: 20, color: isDark ? AppColors.inkDark : AppColors.ink),
                title: Text('API Base URL', style: theme.textTheme.titleMedium?.copyWith(fontSize: 14)),
                subtitle: Text(_backendUrl.isEmpty ? SettingsStore.defaultBackendUrl : _backendUrl, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.mutedFor(isDark))),
                trailing: Icon(Icons.edit_outlined, size: 16, color: AppColors.mutedFor(isDark)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
                onTap: () async {
                  final controller = TextEditingController(text: _backendUrl.isEmpty ? SettingsStore.defaultBackendUrl : _backendUrl);
                  final newUrl = await showDialog<String>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Backend URL'),
                      content: TextField(
                        controller: controller,
                        decoration: const InputDecoration(hintText: 'http://10.0.2.2:8000', border: OutlineInputBorder()),
                        keyboardType: TextInputType.url,
                        autofocus: true,
                      ),
                      actions: [
                        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.of(ctx).pop(controller.text.trim()), child: const Text('Save')),
                      ],
                    ),
                  );
                  if (newUrl != null && newUrl.isNotEmpty) {
                    await settings.setBackendUrl(newUrl);
                    if (!mounted) return;
                    setState(() => _backendUrl = newUrl);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backend URL saved')));
                  }
                },
              ),
            ),
            Divider(height: 1, color: isDark ? AppColors.lineDark : AppColors.line),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.code_rounded, size: 18, color: isDark ? AppColors.inkDark : AppColors.ink),
                  const SizedBox(width: 12),
                  Text('App version', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: isDark ? AppColors.inkDark : AppColors.inkSoft)),
                  const Spacer(),
                  Text('1.0.0', style: TextStyle(fontSize: 14, color: AppColors.mutedFor(isDark))),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 32),
    ]);
    } catch (e, st) {
      // ignore: avoid_print
      print('❌ SettingsScreen build FAILED: $e\n$st');
      return ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Settings failed to render', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Text('$e', style: const TextStyle(color: Colors.red, fontSize: 12)),
        const SizedBox(height: 8),
        Text('$st', style: const TextStyle(fontSize: 10)),
      ]);
    }
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.icon, required this.title, required this.trailing, this.onTap});
  final IconData icon;
  final String title;
  final Widget trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        onTap: onTap,
        leading: Icon(icon, size: 20, color: isDark ? AppColors.inkDark : AppColors.ink),
        title: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14)),
        trailing: trailing,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
      ),
    );
  }
}

class _PermRow extends StatelessWidget {
  const _PermRow({
    required this.icon,
    required this.title,
    required this.granted,
    required this.onEnable,
    this.grantedText = 'Granted',
    this.grantedColor = AppColors.success,
  });
  final IconData icon;
  final String title;
  final bool? granted;
  final VoidCallback onEnable;
  final String grantedText;
  final Color grantedColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isGranted = granted == true;
    
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        onTap: !isGranted ? onEnable : null,
        leading: Icon(icon, size: 20, color: isDark ? AppColors.inkDark : AppColors.ink),
        title: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14)),
        trailing: isGranted
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: grantedColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: grantedColor),
                ),
                child: Text(grantedText, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: grantedColor)),
              )
            : GestureDetector(
                onTap: onEnable,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.paper,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.lineStrong, width: 1.2),
                  ),
                  child: const Text('Enable', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ink)),
                ),
              ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ),
    );
  }
}

class _HowRow extends StatelessWidget {
  const _HowRow({required this.icon, required this.title, required this.subtitle, required this.isDark});
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isDark;
  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.18),
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
          ),
          child: Icon(icon, size: 14, color: AppColors.ink),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.inkFor(isDark))),
              const SizedBox(height: 3),
              Text(subtitle, style: TextStyle(fontSize: 12, height: 1.5, color: AppColors.mutedFor(isDark))),
            ],
          ),
        ),
      ],
    );
  }
}
