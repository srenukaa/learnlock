import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../core/native/native_bridge.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/glass_container.dart';


class AppsScreen extends ConsumerStatefulWidget {
  const AppsScreen({super.key});
  @override
  ConsumerState<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends ConsumerState<AppsScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  List<InstalledApp> _installed = [];
  Set<String> _locked = {};
  bool _loaded = false;
  int _unlockSeconds = 900;

  bool _showLocked = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final native = ref.read(nativeProvider);
      final appsRepo = ref.read(appsRepoProvider);
      final settings = ref.read(settingsStoreProvider);
      debugPrint('[AppsScreen] _load: fetching installed...');
      final installed = await native.getInstalledApps();
      debugPrint('[AppsScreen] _load: installed=${installed.length} sample=${installed.take(3).map((a) => "${a.label}(${a.packageName})").join(", ")}');
      final locked = await appsRepo.lockedPackages();
      debugPrint('[AppsScreen] _load: locked=${locked.length}');
      final unlockSeconds = await settings.unlockSeconds();
      final debugMode = await settings.debugMode();
      debugPrint('[AppsScreen] _load: unlockSeconds=$unlockSeconds debugMode=$debugMode');
      if (!mounted) return;
      setState(() {
        _installed = installed;
        _locked = locked;
        _unlockSeconds = unlockSeconds;
        _loaded = true;
      });
      debugPrint('[AppsScreen] _load: setState done _loaded=true');
    } catch (e, st) {
      debugPrint('[AppsScreen] _load ERROR: $e\n$st');
      if (!mounted) return;
      setState(() => _loaded = true);
    }
  }

  Future<void> _toggle(String packageName) async {
    HapticFeedback.selectionClick();
    final next = Set<String>.from(_locked);
    if (!next.add(packageName)) next.remove(packageName);
    setState(() => _locked = next);
    await ref.read(appsRepoProvider).saveSelectedApps(_installed.where((a) => next.contains(a.packageName)).toList());
    await ref.read(nativeProvider).setLockedPackages(next);
    ref.read(refreshTickProvider.notifier).state++;
  }

  // ignore: unused_element
  Future<void> _editTimer() async {
    var minutes = (_unlockSeconds / 60).round();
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    
    final filteredLocked = _locked.where((pkg) => _matches(pkg)).toList();
    final filteredAvailable = _installed.where((a) => _matches(a.label)).toList();
    
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header area
            Row(
              children: [
                Icon(Icons.shield_outlined, size: 24, color: AppColors.inkFor(isDark)),
                const SizedBox(width: 8),
                Text('App Lock', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.inkFor(isDark))),
              ]
            ),
            const SizedBox(height: 4),
            Text('Select apps to lock and stay focused.', style: TextStyle(fontSize: 14, color: AppColors.mutedFor(isDark))),
            const SizedBox(height: 24),
            
            // Toggle tabs
            Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.paperDark : AppColors.paper,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: isDark ? AppColors.lineDark : AppColors.lineStrong),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _showLocked = true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: _showLocked ? AppColors.accent : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Locked Apps ${_locked.length}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: _showLocked ? AppColors.ink : AppColors.mutedFor(isDark),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _showLocked = false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: !_showLocked ? AppColors.accent : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Unlocked Apps',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: !_showLocked ? AppColors.ink : AppColors.mutedFor(isDark),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            
            // Search bar
            GlassContainer(
              borderRadius: 999,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              showShadow: false,
              blur: 0,
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 18, color: AppColors.mutedFor(isDark)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: const InputDecoration(
                        hintText: 'Search apps...',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 14),
                      ),
                      style: TextStyle(fontSize: 14, color: AppColors.inkFor(isDark)),
                      onChanged: (v) => setState(() => _query = v.toLowerCase()),
                    ),
                  ),
                  if (_query.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: () { _searchController.clear(); setState(() => _query = ''); },
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ]
        ),
      ),
      
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
          children: [
            if (_showLocked) ...[
              if (_locked.isEmpty)
                GlassContainer(
                  borderRadius: 18,
                  padding: const EdgeInsets.all(16),
                  showShadow: false,
                  child: Row(children: [
                    Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppColors.paperMuted, shape: BoxShape.circle, border: Border.all(color: AppColors.lineStrong, width: 1.2)), child: Icon(Icons.lock_open_rounded, size: 18, color: isDark ? AppColors.inkDark : AppColors.ink)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('No apps locked yet', style: theme.textTheme.titleMedium?.copyWith(fontSize: 13)),
                      Text('Tap "+ Add / Remove Apps" below.', style: theme.textTheme.bodySmall),
                    ])),
                  ]),
                )
              else
                for (final pkg in filteredLocked)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlassContainer(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(12),
                      showShadow: false,
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.ink,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _labelFor(pkg).isNotEmpty ? _labelFor(pkg).characters.first.toUpperCase() : '?',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_labelFor(pkg), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium?.copyWith(fontSize: 14, fontWeight: FontWeight.w800)),
                                Text(pkg, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall?.copyWith(fontSize: 10, color: AppColors.mutedFor(isDark))),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.accent),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.lock_rounded, size: 12, color: AppColors.accentDeep),
                                const SizedBox(width: 4),
                                Text('${(_unlockSeconds / 60).round()} min', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.accentDeep)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.mutedFor(isDark)),
                        ],
                      ),
                    ),
                  ),
            ] else ...[
              GlassContainer(
                borderRadius: 18,
                padding: const EdgeInsets.all(8),
                showShadow: false,
                child: Column(children: [
                  for (final app in filteredAvailable) _AppTile(name: app.label, pkg: app.packageName, locked: _locked.contains(app.packageName), onToggle: _toggle),
                  if (filteredAvailable.isEmpty) Padding(padding: const EdgeInsets.all(14), child: Text('No matches for “$_query”', style: theme.textTheme.bodySmall)),
                ]),
              ),
            ]
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: AppButton(
          label: _showLocked ? '+ Add / Remove Apps' : 'Done',
          type: AppButtonType.primary,
          onPressed: () => setState(() => _showLocked = !_showLocked),
        ),
      ),
    ]);
  }

  bool _matches(String text) {
    // text may be pkg or label; search both
    final label = _labelFor(text);
    final pkg = text;
    return _query.isEmpty || label.toLowerCase().contains(_query) || pkg.toLowerCase().contains(_query);
  }

  String _labelFor(String pkg) {
    for (final a in _installed) {
      if (a.packageName == pkg) return a.label;
    }
    return pkg;
  }
}

class _AppTile extends StatelessWidget {
  const _AppTile({required this.name, required this.pkg, required this.locked, required this.onToggle});
  final String name;
  final String pkg;
  final bool locked;
  final ValueChanged<String> onToggle;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: locked ? AppColors.accent.withValues(alpha: 0.16) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => onToggle(pkg),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: locked ? AppColors.ink : (isDark ? AppColors.paperMutedDark : AppColors.paperMuted), borderRadius: BorderRadius.circular(12), border: Border.all(color: locked ? AppColors.ink : (isDark ? AppColors.lineDark : AppColors.lineStrong), width: 1.3)),
                child: Text(name.isNotEmpty ? name.characters.first.toUpperCase() : '?', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: locked ? Colors.white : (isDark ? AppColors.inkDark : AppColors.ink))),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium?.copyWith(fontSize: 13.5)),
                Text(pkg, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall?.copyWith(fontSize: 10)),
              ])),
              const SizedBox(width: 10),
              // Toggle
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 52,
                height: 30,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: locked ? AppColors.ink : (isDark ? AppColors.lineDark : AppColors.line), borderRadius: BorderRadius.circular(999), border: Border.all(color: locked ? AppColors.ink : Colors.transparent, width: 1)),
                child: Align(alignment: locked ? Alignment.centerRight : Alignment.centerLeft, child: Container(width: 24, height: 24, decoration: BoxDecoration(color: locked ? AppColors.accent : Colors.white, shape: BoxShape.circle, border: Border.all(color: locked ? AppColors.ink : AppColors.lineStrong, width: 1)))),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
