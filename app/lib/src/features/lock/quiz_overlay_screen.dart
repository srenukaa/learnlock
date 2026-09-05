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

/// Atelier Quiz Overlay — exam desk that guards the app.
/// Paper sheet, ink header, stamp feedback, 2s auto-unlock on correct.
class QuizOverlayScreen extends ConsumerStatefulWidget {
  const QuizOverlayScreen({super.key, required this.targetPackage});
  final String targetPackage;
  @override
  ConsumerState<QuizOverlayScreen> createState() => _QuizOverlayScreenState();
}

class _QuizOverlayScreenState extends ConsumerState<QuizOverlayScreen> with SingleTickerProviderStateMixin {
  static const _channel = MethodChannel('com.learnlock/native');
  final Set<int> _seenIds = {};
  QuizQuestion? _question;
  int? _selectedIndex;
  bool? _isCorrect;
  bool _isLoading = true;
  bool _isUnlocking = false;
  Timer? _unlockTimer;
  late final AnimationController _stamp = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void initState() {
    super.initState();
    _loadQuestion();
  }

  @override
  void dispose() { _unlockTimer?.cancel(); _stamp.dispose(); super.dispose(); }

  Future<void> _loadQuestion() async {
    setState(() { _isLoading = true; _selectedIndex = null; _isCorrect = null; });
    final repo = ref.read(questionsRepoProvider);
    if (_seenIds.isEmpty) {
      try { _seenIds.addAll(await repo.loadSeenIds()); } catch (_) {}
    }
    final q = await repo.fetchNextQuestion(_seenIds);
    if (!mounted) return;
    if (q == null) {
      final retried = await _attemptSilentRefill();
      if (retried) {
        final r2 = await repo.fetchNextQuestion(_seenIds);
        if (!mounted) return;
        if (r2 != null) {
          // Keep in-memory for no-repeat in this session, but don't persist yet.
          // Only markUsed on correct answer so quit/close keeps it unanswered.
          if (r2.id != null) _seenIds.add(r2.id!);
          setState(() { _question = r2; _isLoading = false; });
          ref.read(questionsServiceProvider).triggerBackgroundFetchIfNeeded(Set<int>.from(_seenIds));
          return;
        }
      }
      setState(() { _question = null; _isLoading = false; });
      return;
    }
    // Defer DB mark until correct answer — quit/close should re-ask.
    if (q.id != null) _seenIds.add(q.id!);
    setState(() { _question = q; _isLoading = false; });
    ref.read(questionsServiceProvider).triggerBackgroundFetchIfNeeded(Set<int>.from(_seenIds));
  }

  Future<bool> _attemptSilentRefill() async {
    try {
      final svc = ref.read(questionsServiceProvider);
      final repo = ref.read(questionsRepoProvider);
      final before = await repo.unseenCount(_seenIds);
      await svc.seedFallback(force: before == 0);
      final afterSeed = await repo.unseenCount(_seenIds);
      if (afterSeed > before) return true;
      final topics = await repo.loadTopics();
      if (topics.isEmpty) return false;
      final ok = await svc.generateAndStore(topics, count: 30).timeout(const Duration(seconds: 8), onTimeout: () => false);
      if (ok) {
        final afterGen = await repo.unseenCount(_seenIds);
        return afterGen > before;
      }
    } catch (_) {}
    return false;
  }

  Future<void> _onRetryEmpty() async {
    setState(() => _isLoading = true);
    await _attemptSilentRefill();
    if (!mounted) return;
    await _loadQuestion();
  }

  Future<void> _onOptionSelected(int index) async {
    if (_isCorrect != null || _question == null || _isUnlocking) return;
    HapticFeedback.selectionClick();
    final correct = index == _question!.correctIndex;
    setState(() { _selectedIndex = index; _isCorrect = correct; });
    _stamp.forward(from: 0);
    if (_question!.id != null) {
      await ref.read(analyticsRepoProvider).logAnswer(questionId: _question!.id!, topic: _question!.topic, wasCorrect: correct, attemptNo: 1);
    }
    if (correct) {
      HapticFeedback.mediumImpact();
      if (_question!.id != null) await ref.read(questionsRepoProvider).markUsed(_question!.id!);
      // 8s auto-unlock; tap anywhere cancels timer and unlocks immediately
      _unlockTimer?.cancel();
      _unlockTimer = Timer(const Duration(seconds: 8), () {
        if (mounted && !_isUnlocking) _unlockApp();
      });
    } else {
      HapticFeedback.heavyImpact();
    }
  }

  void _tapToUnlock() {
    if (_isCorrect != true || _isUnlocking) return;
    HapticFeedback.lightImpact();
    _unlockTimer?.cancel();
    _unlockApp();
  }

  Future<void> _unlockApp() async {
    if (_isUnlocking) return;
    setState(() => _isUnlocking = true);
    try {
      final seconds = await ref.read(settingsStoreProvider).effectiveUnlockSeconds();
      await _channel.invokeMethod('grantUnlock', {'packageName': widget.targetPackage, 'durationMs': seconds * 1000});
      try {
        final locked = await ref.read(appsRepoProvider).lockedPackages();
        if (locked.isNotEmpty) await ref.read(nativeProvider).startMonitoring(locked);
      } catch (_) {}
      try { await _channel.invokeMethod('dismissOverlay'); } catch (_) {}
      try { await _channel.invokeMethod('launchApp', {'packageName': widget.targetPackage}); } catch (_) {}
      await SystemNavigator.pop();
    } on PlatformException catch (e) {
      debugPrint('unlock failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Unlock failed: ${e.message}')));
        setState(() => _isUnlocking = false);
      }
    }
  }

  Future<void> _closeToHome() async {
    HapticFeedback.selectionClick();
    _unlockTimer?.cancel();
    // Keep question unanswered — remove from session seen so it will be re-asked.
    // Do NOT call markSeen/markUsed or persist as answered.
    if (_question?.id != null) {
      _seenIds.remove(_question!.id!);
    }
    // Optionally log quit for analytics but without counting as answered incorrectly?
    // Skipped to keep stats clean — quit is not an attempt.
    try { await _channel.invokeMethod('goHome'); } catch (_) {}
    try { await _channel.invokeMethod('dismissOverlay'); } catch (_) {}
    // Ensure monitor keeps running after close
    try {
      final locked = await ref.read(appsRepoProvider).lockedPackages();
      if (locked.isNotEmpty) await ref.read(nativeProvider).startMonitoring(locked);
    } catch (_) {}
    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (didPop) return; },
      child: Scaffold(
        backgroundColor: isDark ? AppColors.canvasDark : AppColors.canvas,
        body: SafeArea(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _question == null
                  ? _EmptyState(onRetry: _onRetryEmpty, onExit: _unlockApp)
                  : GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _isCorrect == true ? _tapToUnlock : null,
                      child: _QuizBody(
                        question: _question!,
                        selectedIndex: _selectedIndex,
                        isCorrect: _isCorrect,
                        isUnlocking: _isUnlocking,
                        stamp: _stamp,
                        onSelect: _onOptionSelected,
                        onNext: _loadQuestion,
                        onExit: _unlockApp,
                        onClose: _closeToHome,
                        onTapUnlock: _tapToUnlock,
                        targetPackage: widget.targetPackage,
                      ),
                    ),
        ),
      ),
    );
  }
}

class _QuizBody extends StatelessWidget {
  const _QuizBody({required this.question, required this.selectedIndex, required this.isCorrect, required this.isUnlocking, required this.stamp, required this.onSelect, required this.onNext, required this.onExit, required this.onClose, required this.onTapUnlock, required this.targetPackage});
  final QuizQuestion question;
  final int? selectedIndex;
  final bool? isCorrect;
  final bool isUnlocking;
  final AnimationController stamp;
  final ValueChanged<int> onSelect;
  final VoidCallback onNext;
  final VoidCallback onExit;
  final VoidCallback onClose;
  final VoidCallback onTapUnlock;
  final String targetPackage;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final answered = isCorrect != null;
    final correct = isCorrect == true;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Ink header strip — close moved to bottom, only Pass stays here
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Container(padding: const EdgeInsets.all(7), decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white, width: 1)), child: const Icon(Icons.lock_rounded, size: 12, color: AppColors.ink)),
            const SizedBox(width: 10),
            Expanded(child: Text(targetPackage.isEmpty ? 'Locked app' : targetPackage, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white))),
            const SizedBox(width: 8),
            _ExitPill(onTap: onExit),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          Flexible(child: StepBadge(label: question.topic.contains('(') ? question.topic : '${question.topic} • ${difficultyLabel(question.difficulty)}')),
          const SizedBox(width: 8),
          DifficultyPill(difficulty: question.difficulty),
        ]),
      ),
      const SizedBox(height: 14),
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Paper question card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: isDark ? AppColors.paperDark : AppColors.paper, borderRadius: BorderRadius.circular(20), border: Border.all(color: isDark ? AppColors.lineDark : AppColors.lineStrong, width: 1.4), boxShadow: [BoxShadow(color: AppColors.ink, offset: const Offset(3, 3), blurRadius: 0)]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(width: 20, height: 2, color: AppColors.accent),
                  const SizedBox(width: 8),
                  Text('EXAM PAPER', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: isDark ? AppColors.mutedDark : AppColors.muted)),
                  const Spacer(),
                  if (answered)
                    ScaleTransition(
                      scale: CurvedAnimation(parent: stamp, curve: Curves.elasticOut),
                      child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: correct ? AppColors.success : AppColors.danger, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.ink, width: 1.1)), child: Text(correct ? 'CORRECT' : 'TRY AGAIN', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.7, color: Colors.white))),
                    ),
                ]),
                const SizedBox(height: 12),
                Text(question.question, style: theme.textTheme.headlineSmall?.copyWith(fontSize: 17.5, height: 1.35)),
              ]),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < question.choices.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ChoiceTile(index: i, text: question.choices[i], state: _tileState(i, selectedIndex, isCorrect, question.correctIndex), onTap: answered || isUnlocking ? null : () => onSelect(i)),
              ),
            const SizedBox(height: 8),
            if (answered) ...[
              ScaleTransition(
                scale: CurvedAnimation(parent: stamp, curve: Curves.easeOutBack),
                child: GlassContainer(
                  borderRadius: 16,
                  padding: const EdgeInsets.all(14),
                  color: correct ? AppColors.successSoft : AppColors.dangerSoft,
                  borderColor: correct ? AppColors.success : AppColors.danger,
                  showShadow: false,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(padding: const EdgeInsets.all(7), decoration: BoxDecoration(color: correct ? AppColors.success : AppColors.danger, shape: BoxShape.circle, border: Border.all(color: AppColors.ink, width: 1)), child: Icon(correct ? Icons.check_rounded : Icons.close_rounded, size: 14, color: Colors.white)),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(correct ? 'Stamped correct' : 'Not this one', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: correct ? AppColors.success : AppColors.danger)),
                      const SizedBox(height: 4),
                      Text(question.explanation, style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.ink)),
                    ])),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              if (correct)
                isUnlocking
                    ? const Center(child: Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator()))
                    : InkWell(
                        onTap: onTapUnlock,
                        borderRadius: BorderRadius.circular(12),
                        child: GlassContainer(
                          borderRadius: 12,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          color: AppColors.successSoft,
                          borderColor: AppColors.success.withValues(alpha: 0.3),
                          showShadow: false,
                          child: Row(children: [
                            Icon(Icons.touch_app_rounded, size: 16, color: AppColors.success),
                            const SizedBox(width: 8),
                            Expanded(child: Text('Tap anywhere to open app — auto in 8s', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.success))),
                            const Icon(Icons.arrow_forward_rounded, size: 14, color: AppColors.success),
                          ]),
                        ),
                      ),
            ],
          ]),
        ),
      ),
      // Bottom bar — close lives here, not header
      if (!answered && !isUnlocking)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: AppButton(
              label: 'Close',
              icon: Icons.close_rounded,
              type: AppButtonType.secondary,
              onPressed: onClose,
            ),
          ),
        )
      else if (answered && !correct && !isUnlocking)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(child: AppButton(label: 'Close', icon: Icons.close_rounded, type: AppButtonType.secondary, onPressed: onClose)),
            const SizedBox(width: 12),
            Expanded(child: AppButton(label: 'Next paper →', icon: Icons.refresh_rounded, onPressed: onNext)),
          ]),
        )
      else
        const SizedBox(height: 12),
    ]);
  }

  _TileState _tileState(int i, int? selected, bool? isCorrect, int correctIdx) {
    if (selected == null || isCorrect == null) return selected == i ? _TileState.selected : _TileState.idle;
    if (i == selected) return isCorrect ? _TileState.correct : _TileState.wrong;
    if (i == correctIdx && isCorrect == false) return _TileState.hint;
    return _TileState.idle;
  }
}

enum _TileState { idle, selected, correct, wrong, hint }

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({required this.index, required this.text, required this.state, this.onTap});
  final int index;
  final String text;
  final _TileState state;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    Color bg, border, fg;
    Widget? trailing;
    switch (state) {
      case _TileState.correct:
        bg = AppColors.success; border = AppColors.ink; fg = Colors.white; trailing = Container(width: 22, height: 22, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: AppColors.ink, width: 1)), child: const Icon(Icons.check_rounded, size: 12, color: AppColors.success));
        break;
      case _TileState.wrong:
        bg = AppColors.danger; border = AppColors.ink; fg = Colors.white; trailing = Container(width: 22, height: 22, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: AppColors.ink, width: 1)), child: const Icon(Icons.close_rounded, size: 12, color: AppColors.danger));
        break;
      case _TileState.hint:
        bg = AppColors.success.withValues(alpha: 0.14); border = AppColors.success.withValues(alpha: 0.5); fg = scheme.onSurface;
        break;
      case _TileState.selected:
        bg = AppColors.ink; border = AppColors.ink; fg = Colors.white; trailing = Container(width: 22, height: 22, decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1)), child: const Icon(Icons.check_rounded, size: 12, color: AppColors.ink));
        break;
      case _TileState.idle:
        bg = isDark ? AppColors.paperDark : AppColors.paper; border = isDark ? AppColors.lineDark : AppColors.lineStrong; fg = scheme.onSurface;
        break;
    }
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: border, width: 1.4), boxShadow: state == _TileState.idle ? [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0 : 0.04), blurRadius: 10, offset: const Offset(0, 4))] : (state == _TileState.selected || state == _TileState.correct || state == _TileState.wrong ? [BoxShadow(color: AppColors.ink, offset: const Offset(2, 2), blurRadius: 0)] : null)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 30, height: 30, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: state == _TileState.selected || state == _TileState.correct || state == _TileState.wrong ? Colors.white.withValues(alpha: 0.96) : (isDark ? AppColors.paperMutedDark : AppColors.paperMuted), border: Border.all(color: state == _TileState.selected || state == _TileState.correct || state == _TileState.wrong ? Colors.white : (isDark ? AppColors.lineDark : AppColors.lineStrong), width: 1.2)), child: state == _TileState.correct || state == _TileState.wrong ? Icon(state == _TileState.correct ? Icons.check_rounded : Icons.close_rounded, size: 12, color: state == _TileState.correct ? AppColors.success : AppColors.danger) : Text(String.fromCharCode(65 + index), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: state == _TileState.selected ? AppColors.ink : scheme.onSurface))),
          const SizedBox(width: 12),
          Expanded(child: Padding(padding: const EdgeInsets.only(top: 4), child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.4, color: fg)))),
          if (trailing != null) ...[const SizedBox(width: 8), trailing],
        ]),
      ),
    );
  }
}

class _ExitPill extends StatelessWidget {
  const _ExitPill({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white, width: 1.2)), child: Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 16, height: 16, alignment: Alignment.center, decoration: BoxDecoration(color: AppColors.ink, shape: BoxShape.circle), child: const Text('◐', style: TextStyle(fontSize: 9, color: Colors.white))), const SizedBox(width: 6), const Text('Pass', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.ink))])),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onRetry, required this.onExit});
  final VoidCallback onRetry;
  final VoidCallback onExit;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: isDark ? AppColors.paperDark : AppColors.paper, shape: BoxShape.circle, border: Border.all(color: AppColors.lineStrong, width: 1.4), boxShadow: [BoxShadow(color: AppColors.ink, offset: const Offset(3, 3), blurRadius: 0)]), child: Icon(Icons.description_outlined, size: 32, color: isDark ? AppColors.mutedDark : AppColors.muted)),
          const SizedBox(height: 16),
          Text('Paper tray empty', style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text('No questions on the desk. Try to refill from backups.', style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: 18),
          AppButton(label: 'Try refill', icon: Icons.refresh_rounded, onPressed: onRetry),
          const SizedBox(height: 10),
          AppButton(label: 'Use 5-min pass', type: AppButtonType.secondary, icon: Icons.warning_amber_rounded, onPressed: onExit),
        ]),
      ),
    );
  }
}
