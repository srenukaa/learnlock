import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/glass_container.dart';
import '../../core/widgets/step_badge.dart';
import '../questions/domain/quiz_question.dart';
import '../questions/domain/topic_catalog.dart';

enum LockPhase { loading, answering, correct, wrongRetry, exhausted, emptyPool }

/// Atelier Exam — LockScreen
/// Paper exam sheet, ink stamps, hard shadows.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key, required this.packageName});
  final String packageName;
  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> with SingleTickerProviderStateMixin {
  LockPhase _phase = LockPhase.loading;
  QuizQuestion? _question;
  int _attemptNo = 0;
  int? _selectedIndex;
  int _unlockSeconds = 900;
  final Set<int> _seenIds = {};
  late final AnimationController _stamp = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    _loadNextQuestion();
    _loadUnlockSeconds();
  }

  Future<void> _loadUnlockSeconds() async {
    final s = await ref.read(settingsStoreProvider).effectiveUnlockSeconds();
    if (mounted) setState(() => _unlockSeconds = s);
  }

  Future<void> _loadNextQuestion() async {
    final repo = ref.read(questionsRepoProvider);
    if (_seenIds.isEmpty) {
      try { _seenIds.addAll(await repo.loadSeenIds()); } catch (_) {}
    }
    final q = await repo.fetchNextQuestion(_seenIds);
    if (!mounted) return;
    if (q == null) { setState(() => _phase = LockPhase.emptyPool); return; }
    if (q.id != null) { _seenIds.add(q.id!); unawaited(repo.markSeen(q.id!)); }
    setState(() { _question = q; _selectedIndex = null; _attemptNo += 1; _phase = LockPhase.answering; });
    ref.read(questionsServiceProvider).triggerBackgroundFetchIfNeeded(Set<int>.from(_seenIds));
  }

  Future<void> _submit() async {
    final q = _question;
    final idx = _selectedIndex;
    if (q == null || idx == null) return;
    HapticFeedback.mediumImpact();
    final correct = idx == q.correctIndex;
    await ref.read(analyticsRepoProvider).logAnswer(questionId: q.id!, topic: q.topic, wasCorrect: correct, attemptNo: _attemptNo);
    if (!mounted) return;
    if (correct) {
      await ref.read(questionsRepoProvider).markUsed(q.id!);
      setState(() => _phase = LockPhase.correct);
      _stamp.forward(from: 0);
    } else {
      HapticFeedback.heavyImpact();
      setState(() => _phase = _attemptNo >= 2 ? LockPhase.exhausted : LockPhase.wrongRetry);
      _stamp.forward(from: 0);
    }
  }

  Future<void> _continueToApp() async {
    final native = ref.read(nativeProvider);
    await native.grantUnlock(widget.packageName, _unlockSeconds * 1000);
    unawaited(ref.read(questionsServiceProvider).refillIfNeeded());
    await native.launchApp(widget.packageName);
    await _exit();
  }

  Future<void> _emergencyUnlock() async {
    final native = ref.read(nativeProvider);
    await ref.read(analyticsRepoProvider).logEmergencyUnlock();
    await native.grantUnlock(widget.packageName, 5 * 60 * 1000);
    await native.launchApp(widget.packageName);
    await _exit();
  }

  Future<void> _quit() async { await ref.read(nativeProvider).goHome(); await _exit(); }
  Future<void> _exit() async => SystemNavigator.pop();

  @override
  void dispose() { _stamp.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: isDark ? AppColors.canvasDark : AppColors.canvas,
        body: SafeArea(
          child: switch (_phase) {
            LockPhase.loading => const Center(child: CircularProgressIndicator()),
            LockPhase.emptyPool => _EmptyPool(onEmergency: _emergencyUnlock, onQuit: _quit),
            LockPhase.exhausted => _Exhausted(onEmergency: _emergencyUnlock, onQuit: _quit),
            LockPhase.correct => _ResultSheet(
                stamp: _stamp, icon: Icons.check_rounded, color: AppColors.success, title: 'Correct — stamp up!',
                subtitle: 'Ink dry. Your focus is earned.',
                explanation: _question?.explanation ?? '', actionLabel: 'Open  ${_shortPkg(widget.packageName)}  (${(_unlockSeconds / 60).ceil()} min)', onAction: _continueToApp),
            LockPhase.wrongRetry => _ResultSheet(
                stamp: _stamp, icon: Icons.close_rounded, color: AppColors.danger, title: 'Not quite — retry',
                subtitle: 'One chance left. Read the why.',
                explanation: _question?.explanation ?? '', actionLabel: 'Next paper  →', onAction: _loadNextQuestion, secondary: _SecondaryActions(onEmergency: _emergencyUnlock, onQuit: _quit)),
            LockPhase.answering => _QuestionSheet(question: _question!, selectedIndex: _selectedIndex, onSelect: (i) => setState(() => _selectedIndex = i), onSubmit: _submit, attemptNo: _attemptNo, packageName: widget.packageName),
          },
        ),
      ),
    );
  }

  String _shortPkg(String p) {
    if (p.isEmpty) return 'app';
    final segs = p.split('.');
    return segs.isNotEmpty ? segs.last : p;
  }
}

// ── Question sheet ─────────────────────────────────

class _QuestionSheet extends StatelessWidget {
  const _QuestionSheet({required this.question, required this.selectedIndex, required this.onSelect, required this.onSubmit, required this.attemptNo, required this.packageName});
  final QuizQuestion question;
  final int? selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onSubmit;
  final int attemptNo;
  final String packageName;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Atelier header — ink strip
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Container(padding: const EdgeInsets.all(7), decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white, width: 1)), child: const Icon(Icons.lock_rounded, size: 14, color: AppColors.ink)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(packageName.isEmpty ? 'Locked app' : packageName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
              Text('Solve to unlock • Attempt $attemptNo/2', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.7))),
            ])),
            const SizedBox(width: 8),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white.withValues(alpha: 0.18), width: 1)), child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.timer_outlined, size: 12, color: Colors.white), const SizedBox(width: 4), Text('~45s', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.9)))])),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          StepBadge(label: question.topic.contains('(') ? question.topic : '${question.topic} • ${difficultyLabel(question.difficulty)}'),
          const Spacer(),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.ink, width: 1.1)), child: Text('PAPER $attemptNo', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.6, color: AppColors.ink))),
        ]),
      ),
      const SizedBox(height: 14),
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Exam paper
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: isDark ? AppColors.paperDark : AppColors.paper, borderRadius: BorderRadius.circular(20), border: Border.all(color: isDark ? AppColors.lineDark : AppColors.lineStrong, width: 1.4), boxShadow: [BoxShadow(color: AppColors.ink, offset: const Offset(3, 3), blurRadius: 0)]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(width: 22, height: 2, color: AppColors.accent),
                  const SizedBox(width: 8),
                  Text('QUESTION', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: isDark ? AppColors.mutedDark : AppColors.muted)),
                  const Spacer(),
                  Text('Q${question.id ?? '—'}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: isDark ? AppColors.mutedDark : AppColors.muted)),
                ]),
                const SizedBox(height: 12),
                Text(question.question, style: theme.textTheme.headlineSmall?.copyWith(fontSize: 18, height: 1.35)),
                const SizedBox(height: 10),
                Container(height: 1, color: isDark ? AppColors.lineDark : AppColors.line),
                const SizedBox(height: 10),
                Text('Choose one', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: isDark ? AppColors.mutedDark : AppColors.muted)),
              ]),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < question.choices.length; i++) Padding(padding: const EdgeInsets.only(bottom: 10), child: _ChoiceTile(index: i, text: question.choices[i], selected: selectedIndex == i, onTap: () => onSelect(i))),
          ]),
        ),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: AppButton(label: 'Submit answer', icon: Icons.check_rounded, onPressed: selectedIndex == null ? null : onSubmit)),
    ]);
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({required this.index, required this.text, required this.selected, required this.onTap});
  final int index;
  final String text;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : (isDark ? AppColors.paperDark : AppColors.paper),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? AppColors.ink : (isDark ? AppColors.lineDark : AppColors.lineStrong), width: 1.4),
          boxShadow: selected ? [BoxShadow(color: AppColors.accent, offset: const Offset(2, 2), blurRadius: 0)] : [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0 : 0.04), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? AppColors.accent : (isDark ? AppColors.paperMutedDark : AppColors.paperMuted), border: Border.all(color: selected ? AppColors.ink : (isDark ? AppColors.lineDark : AppColors.lineStrong), width: 1.2)),
            child: Text(String.fromCharCode(65 + index), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: selected ? AppColors.ink : scheme.onSurface)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Padding(padding: const EdgeInsets.only(top: 4), child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.4, color: selected ? Colors.white : scheme.onSurface)))),
          if (selected) ...[const SizedBox(width: 8), Container(width: 22, height: 22, decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)), child: const Icon(Icons.check_rounded, size: 12, color: AppColors.ink))],
        ]),
      ),
    );
  }
}

// ── Result sheet ───────────────────────────────────

class _ResultSheet extends StatelessWidget {
  const _ResultSheet({required this.stamp, required this.icon, required this.color, required this.title, required this.subtitle, required this.explanation, required this.actionLabel, required this.onAction, this.secondary});
  final AnimationController stamp;
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String explanation;
  final String actionLabel;
  final VoidCallback onAction;
  final Widget? secondary;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Stamp
          Center(
            child: ScaleTransition(
              scale: CurvedAnimation(parent: stamp, curve: Curves.elasticOut),
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: AppColors.ink, width: 2), boxShadow: [BoxShadow(color: AppColors.ink, offset: const Offset(4, 4), blurRadius: 0)]),
                child: Icon(icon, size: 46, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 22)),
          const SizedBox(height: 4),
          Text(subtitle, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          GlassContainer(
            borderRadius: 18,
            padding: const EdgeInsets.all(16),
            color: isDark ? AppColors.paperDark : AppColors.paper,
            showShadow: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 3, height: 16, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999))),
                const SizedBox(width: 8),
                Text('WHY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1, color: color)),
              ]),
              const SizedBox(height: 8),
              Text(explanation, style: Theme.of(context).textTheme.bodyMedium),
            ]),
          ),
          const SizedBox(height: 18),
          AppButton(label: actionLabel, icon: Icons.arrow_forward_rounded, onPressed: onAction),
          if (secondary != null) ...[const SizedBox(height: 12), secondary!],
        ]),
      ),
    );
  }
}

class _SecondaryActions extends StatelessWidget {
  const _SecondaryActions({required this.onEmergency, required this.onQuit});
  final VoidCallback onEmergency;
  final VoidCallback onQuit;
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      AppButton(label: 'Emergency pass (5 min)', type: AppButtonType.secondary, icon: Icons.warning_amber_rounded, onPressed: onEmergency),
      const SizedBox(height: 10),
      TextButton(onPressed: onQuit, child: const Text('Quit to home')),
    ]);
  }
}

class _EmptyPool extends StatelessWidget {
  const _EmptyPool({required this.onEmergency, required this.onQuit});
  final VoidCallback onEmergency;
  final VoidCallback onQuit;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: isDark ? AppColors.paperDark : AppColors.paper, shape: BoxShape.circle, border: Border.all(color: AppColors.lineStrong, width: 1.4), boxShadow: [BoxShadow(color: AppColors.ink, offset: const Offset(3, 3), blurRadius: 0)]), child: Icon(Icons.description_outlined, size: 36, color: isDark ? AppColors.mutedDark : AppColors.muted)),
          const SizedBox(height: 18),
          Text('Paper tray empty', style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text('No questions on the desk and no connection to refill.\nUse a pass or go home.', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          AppButton(label: 'Emergency pass (5 min)', type: AppButtonType.secondary, icon: Icons.warning_amber_rounded, onPressed: onEmergency),
          const SizedBox(height: 10),
          TextButton(onPressed: onQuit, child: const Text('Quit')),
        ]),
      ),
    );
  }
}

class _Exhausted extends StatelessWidget {
  const _Exhausted({required this.onEmergency, required this.onQuit});
  final VoidCallback onEmergency;
  final VoidCallback onQuit;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: AppColors.danger, shape: BoxShape.circle, border: Border.all(color: AppColors.ink, width: 2), boxShadow: [BoxShadow(color: AppColors.ink, offset: const Offset(4, 4), blurRadius: 0)]), child: const Icon(Icons.block_rounded, size: 36, color: Colors.white)),
          const SizedBox(height: 18),
          Text('Two papers spent', style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text('No more retries this round. Use a 5-min pass or step away.', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          AppButton(label: 'Emergency pass (5 min)', icon: Icons.warning_amber_rounded, onPressed: onEmergency),
          const SizedBox(height: 10),
          AppButton(label: 'Quit to home', type: AppButtonType.secondary, onPressed: onQuit),
        ]),
      ),
    );
  }
}
