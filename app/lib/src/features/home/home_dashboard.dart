import 'dart:async';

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
import '../../core/widgets/section_header.dart';
import '../../core/widgets/select_chip.dart';
import '../analytics/data/analytics_repository.dart';
import '../questions/data/questions_repository.dart';
import '../questions/domain/quiz_question.dart';

class HomeDashboard extends ConsumerStatefulWidget {
  const HomeDashboard({super.key});
  @override
  ConsumerState<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends ConsumerState<HomeDashboard> with WidgetsBindingObserver {
  late Future<(AnswerStats, int, List<TopicStat>, bool, bool, bool, bool, bool, List<TopicSelection>, int, Set<String>)> _future;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
    Future.microtask(() => ref.read(questionsServiceProvider).refillIfNeeded());
    Future.microtask(_ensureMonitoring);
    // Poll DB + permissions every 4s while mounted — ensures revocation is detected
    // even when Home tab is not top (IndexedStack keeps it alive) and answers
    // from LockActivity (separate engine) appear without manual refresh.
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted) return;
      setState(_loadData);
    });
  }

  void _loadData() {
    _future = _load(
      ref.read(analyticsRepoProvider),
      ref.read(nativeProvider),
      ref.read(questionsRepoProvider),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(questionsServiceProvider).refillIfNeeded();
      _ensureMonitoring();
      setState(_loadData);
    }
  }

  Future<void> _ensureMonitoring() async {
    try {
      final native = ref.read(nativeProvider);
      final running = await native.isMonitoringActive();
      if (!running) {
        final locked = await ref.read(appsRepoProvider).lockedPackages();
        if (locked.isNotEmpty) await native.startMonitoring(locked);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<(AnswerStats, int, List<TopicStat>, bool, bool, bool, bool, bool, List<TopicSelection>, int, Set<String>)> _load(
    AnalyticsRepository analytics,
    NativeActions native,
    QuestionsRepository questions,
  ) async {
    final totals = await analytics.totals();
    final emergencies = await analytics.emergencyCount();
    final rawStats = await analytics.topicStats();
    final usageAccess = await native.hasUsageAccess();
    final overlays = await native.canDrawOverlays();
    final battery = await native.isIgnoringBatteryOptimizations();
    final notif = await native.hasNotificationPermission();
    final monitoring = await native.isMonitoringActive();
    final topics = await questions.loadTopics();
    final todayUsage = await native.getLockedUsageTodayMinutes();
    final locked = await ref.read(appsRepoProvider).lockedPackages();

    // Merge selected topics into stats so performance reflects current selection
    // even when 0 answers yet, and filters out legacy topics no longer selected.
    final topicStats = _mergeStatsWithSelection(rawStats, topics);

    return (totals, emergencies, topicStats, usageAccess, overlays, battery, notif, monitoring, topics, todayUsage, locked);
  }

  List<TopicStat> _mergeStatsWithSelection(List<TopicStat> raw, List<TopicSelection> selected) {
    // Keep all answered topics plus zero-state for every currently selected topic.
    // This ensures "Topic Performance" reflects both what the user just answered
    // (even if legacy) and what they have selected for the future.
    final byTopic = <String, TopicStat>{};
    for (final s in raw) {
      final key = normalizeTopicName(s.topic).toLowerCase();
      byTopic[key] = s;
    }
    for (final t in selected) {
      final key = normalizeTopicName(t.name).toLowerCase();
      if (!byTopic.containsKey(key)) {
        byTopic[key] = TopicStat(topic: t.name, answered: 0, correct: 0);
      }
    }
    // Order: selected topics first (in user-chosen order), then any extra
    // answered topics not in selection (legacy) sorted by answered desc.
    final ordered = <TopicStat>[];
    final seen = <String>{};
    for (final t in selected) {
      final key = normalizeTopicName(t.name).toLowerCase();
      if (byTopic.containsKey(key) && !seen.contains(key)) {
        ordered.add(byTopic[key]!);
        seen.add(key);
      }
    }
    final remaining = byTopic.entries.where((e) => !seen.contains(e.key)).map((e) => e.value).toList()
      ..sort((a, b) => b.answered.compareTo(a.answered));
    ordered.addAll(remaining);
    return ordered;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(refreshTickProvider, (prev, next) => setState(_loadData));
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return FutureBuilder<(AnswerStats, int, List<TopicStat>, bool, bool, bool, bool, bool, List<TopicSelection>, int, Set<String>)>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final (totals, emergencies, topicStats, usageAccess, overlays, battery, notif, monitoring, topics, todayUsage, locked) = snapshot.data!;
        final accuracy = totals.answered == 0 ? 0 : (totals.accuracy * 100).round();
        final accuracyDouble = totals.answered == 0 ? 0.0 : totals.accuracy;

        return RefreshIndicator(
          onRefresh: () async {
            HapticFeedback.selectionClick();
            setState(_loadData);
            await ref.read(questionsServiceProvider).refillIfNeeded();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
            children: [
              // 1. Focus Score Card
              GlassContainer(
                child: Row(
                  children: [
                    SizedBox(
                      width: 140,
                      height: 140,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 100,
                            height: 100,
                            child: CustomPaint(
                              painter: _FocusScorePainter(accuracyDouble, AppColors.success),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '$accuracy%',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w900,
                                  color: isDark ? AppColors.inkDark : AppColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Today's Focus Score",
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: isDark ? AppColors.inkDark : AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _StatRow(label: 'Correct Answers', value: '${totals.correct}', isDark: isDark),
                          const SizedBox(height: 4),
                          _StatRow(label: 'Wrong Answers', value: '${totals.wrong}', isDark: isDark),
                          const SizedBox(height: 4),
                          _StatRow(label: 'Questions Answered', value: '${totals.answered}', isDark: isDark),
                          const SizedBox(height: 4),
                          _StatRow(label: 'Accuracy', value: '$accuracy%', isDark: isDark),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // 2. Overview (Today) Row
              SectionHeader(
                title: 'Overview (Today)',
                trailing: Text('View All', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _MiniCard(icon: Icons.check_circle_rounded, color: AppColors.success, value: '${totals.correct}', label: 'Correct', trend: '')),
                  const SizedBox(width: 8),
                  Expanded(child: _MiniCard(icon: Icons.cancel_rounded, color: AppColors.danger, value: '${totals.wrong}', label: 'Wrong', trend: '')),
                  const SizedBox(width: 8),
                  Expanded(child: _MiniCard(icon: Icons.warning_rounded, color: AppColors.orange, value: '$emergencies', label: 'Emergency', trend: '')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniCard(
                      icon: Icons.access_time_rounded,
                      color: AppColors.violet,
                      value: '${todayUsage ~/ 60}h ${todayUsage % 60}m',
                      label: 'Focus Time',
                      trend: '',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // 3. Topic Performance Card
              SectionHeader(
                title: 'Topic Performance',
                trailing: GestureDetector(
                  onTap: () => context.push('/settings/topics'),
                  child: Text('View Details', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
                ),
              ),
              const SizedBox(height: 12),
              GlassContainer(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (topicStats.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text('No data yet', style: theme.textTheme.bodySmall),
                      ),
                    for (int i = 0; i < topicStats.length; i++) ...[
                      _TopicPerformanceRow(stat: topicStats[i], isStrongest: i == 0, isDark: isDark),
                      if (i != topicStats.length - 1) const SizedBox(height: 16),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // 5. Your Selected Topics
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Your Selected Topics',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.2, color: isDark ? AppColors.inkDark : AppColors.ink),
                  ),
                  GestureDetector(
                    onTap: () => context.push('/settings/topics'),
                    child: Text('Edit', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => context.push('/settings/topics'),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final t in topics)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Column(
                            children: [
                              SelectChip(
                                label: t.name,
                                selected: true,
                                onTap: () => context.push('/settings/topics'),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: (isDark ? AppColors.paperDark : AppColors.paper),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: AppColors.line),
                                ),
                                child: Text(
                                  t.difficulty,
                                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.muted),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (topics.isEmpty)
                        Text('No topics selected', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // 6. Locked Apps - Add/Remove from Home
              SectionHeader(
                title: 'Locked Apps',
                trailing: TextButton(
                  onPressed: () => ref.read(navIndexProvider.notifier).state = 1,
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  child: Text('Manage', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
                ),
              ),
              const SizedBox(height: 12),
              GlassContainer(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (locked.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(color: AppColors.paperMuted, shape: BoxShape.circle, border: Border.all(color: AppColors.lineStrong)),
                              child: Icon(Icons.lock_open_rounded, size: 16, color: isDark ? AppColors.inkDark : AppColors.ink),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('No apps locked yet', style: theme.textTheme.titleMedium?.copyWith(fontSize: 13)),
                                  Text('Tap below to add apps to lock.', style: theme.textTheme.bodySmall),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final pkg in locked.take(5))
                        Builder(builder: (context) {
                          final label = pkg.split('.').last;
                          final display = label.isNotEmpty ? '${label[0].toUpperCase()}${label.substring(1)}' : pkg;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                AppIcon(packageName: pkg, label: display, size: 36),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(display, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
                                      Text(pkg, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall?.copyWith(fontSize: 9, color: AppColors.muted)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                    if (locked.length > 5)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('+ ${locked.length - 5} more', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                      ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: AppButton(
                        label: locked.isEmpty ? 'Add Apps to Lock' : 'Add / Remove Apps',
                        icon: locked.isEmpty ? Icons.add_rounded : Icons.settings_rounded,
                        onPressed: () => ref.read(navIndexProvider.notifier).state = 1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Permission warning — now checks all critical perms regularly (revoke detection per plan)
              if (!usageAccess || !overlays || !battery || !notif || !monitoring)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GestureDetector(
                    onTap: () => ref.read(navIndexProvider.notifier).state = 2,
                    child: GlassContainer(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(14),
                      borderColor: AppColors.danger.withValues(alpha: 0.35),
                      color: AppColors.dangerSoft,
                      showShadow: false,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(color: AppColors.danger, shape: BoxShape.circle, border: Border.all(color: AppColors.ink, width: 1)),
                              child: const Icon(Icons.warning_amber_rounded, size: 14, color: Colors.white)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Guard may be idle', style: theme.textTheme.titleMedium?.copyWith(fontSize: 13, color: AppColors.danger)),
                                const SizedBox(height: 2),
                                Text(
                                  () {
                                    final missing = <String>[];
                                    if (!usageAccess) missing.add('Usage Access');
                                    if (!overlays) missing.add('Display Over Apps');
                                    if (!battery) missing.add('Battery Exemption');
                                    if (!notif) missing.add('Notifications');
                                    if (!monitoring) missing.add('Monitor');
                                    return '${missing.join(' • ')} off — tap to fix in Settings.';
                                  }(),
                                  style: theme.textTheme.bodySmall?.copyWith(color: AppColors.inkSoft),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.danger),
                        ],
                      ),
                    ),
                  ),
                ),

              // Debug banner
              FutureBuilder<bool>(
                future: ref.read(settingsStoreProvider).debugMode(),
                builder: (context, dbgSnap) {
                  if (dbgSnap.data != true) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: GlassContainer(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(12),
                      color: AppColors.accentSoft,
                      borderColor: AppColors.ink.withValues(alpha: 0.12),
                      showShadow: false,
                      child: Row(
                        children: [
                          Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(color: AppColors.success, shape: BoxShape.circle, border: Border.all(color: AppColors.ink, width: 1)),
                              child: const Icon(Icons.bug_report_rounded, size: 12, color: Colors.white)),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Text('Debug mode active', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: AppColors.inkSoft))),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.label, required this.value, required this.isDark});
  final String label;
  final String value;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? AppColors.mutedDark : AppColors.muted)),
        Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: isDark ? AppColors.inkDark : AppColors.ink)),
      ],
    );
  }
}

class _MiniCard extends StatelessWidget {
  const _MiniCard({required this.icon, required this.color, required this.value, required this.label, required this.trend});
  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final String trend;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: const EdgeInsets.all(10),
      borderRadius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(height: 10),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.muted)),
        ],
      ),
    );
  }
}

class _TopicPerformanceRow extends StatelessWidget {
  const _TopicPerformanceRow({required this.stat, required this.isStrongest, required this.isDark});
  final TopicStat stat;
  final bool isStrongest;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final pct = (stat.accuracy * 100).round();
    final tone = stat.accuracy >= 0.75 ? AppColors.success : stat.accuracy >= 0.5 ? AppColors.orange : AppColors.danger;
    
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Text(stat.topic, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: isDark ? AppColors.inkDark : AppColors.ink)),
                  if (isStrongest) ...[
                    const SizedBox(width: 6),
                    const Text('🏆', style: TextStyle(fontSize: 12)),
                  ],
                ],
              ),
            ),
            Text('$pct%', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: tone)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: stat.accuracy,
            minHeight: 8,
            backgroundColor: isDark ? AppColors.lineDark : AppColors.line,
            valueColor: AlwaysStoppedAnimation(tone),
          ),
        ),
      ],
    );
  }
}

class _FocusScorePainter extends CustomPainter {
  _FocusScorePainter(this.progress, this.color);
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final trackPaint = Paint()
      ..color = color.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
      
    final progressPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 6;
    
    // Draw background track
    canvas.drawCircle(center, radius, trackPaint);
    
    // Draw progress arc starting from top (-pi/2)
    final sweepAngle = 2 * 3.14159265359 * progress;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -3.14159265359 / 2,
      sweepAngle,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _FocusScorePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}
