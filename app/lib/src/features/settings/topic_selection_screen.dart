// ignore_for_file: curly_braces_in_flow_control_structures
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/glass_container.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/select_chip.dart';
import '../questions/domain/quiz_question.dart';
import '../questions/domain/topic_catalog.dart';

class TopicSelectionScreen extends ConsumerStatefulWidget {
  const TopicSelectionScreen({super.key});
  @override
  ConsumerState<TopicSelectionScreen> createState() => _TopicSelectionScreenState();
}

class _TopicSelectionScreenState extends ConsumerState<TopicSelectionScreen> {
  final Map<String, String> _selected = {};
  String _query = '';
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final topics = await ref.read(questionsRepoProvider).loadTopics();
    if (!mounted) return;
    setState(() {
      for (final t in topics) _selected[t.name] = t.difficulty;
      _loading = false;
    });
  }

  void _toggle(String topic) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selected.containsKey(topic)) _selected.remove(topic);
      else if (_selected.length < 5) _selected[topic] = 'intermediate';
      else ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Up to 5 topics — remove one to swap')));
    });
  }

  Future<void> _save() async {
    if (!isValidTopicSelection(_selected.length)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pick at least 2 topics')));
      return;
    }
    final toSave = _selected.entries.map((e) => TopicSelection(name: e.key, difficulty: e.value)).toList();
    await ref.read(questionsRepoProvider).saveTopics(toSave);
    // Notify HomeDashboard (same engine, via IndexedStack) to reload its
    // merged topicStats immediately, not just on next 4s poll.
    try { ref.read(refreshTickProvider.notifier).state++; } catch (_) {}
    // Also trigger background question generation for the new selection.
    try { unawaited(ref.read(questionsServiceProvider).generateAndStore(toSave, count: 30)); } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Desk updated — next papers will use these topics')));
    context.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final canSave = isValidTopicSelection(_selected.length);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Customize desk'),
        centerTitle: false,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Container(height: 1, color: isDark ? AppColors.lineDark : AppColors.line)),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text('Topics shape your papers', style: theme.textTheme.titleMedium?.copyWith(fontSize: 13))),
              Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: canSave ? AppColors.success : AppColors.paper, borderRadius: BorderRadius.circular(999), border: Border.all(color: canSave ? AppColors.success : AppColors.lineStrong, width: 1.2)), child: Text('${_selected.length}/5', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: canSave ? Colors.white : AppColors.muted))),
            ]),
            const SizedBox(height: 10),
            TextField(decoration: InputDecoration(hintText: 'Search topics…', prefixIcon: const Icon(Icons.search_rounded, size: 18), suffixIcon: _query.isNotEmpty ? IconButton(icon: const Icon(Icons.close_rounded, size: 16), onPressed: () => setState(() => _query = '')) : null), onChanged: (v) => setState(() => _query = v.toLowerCase())),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 18, 16, 0), children: [
            for (final cat in topicCatalog)
              if (_query.isEmpty || cat.name.toLowerCase().contains(_query) || cat.topics.any((t) => t.toLowerCase().contains(_query))) ...[
                SectionHeader(title: cat.name, subtitle: '${cat.topics.length} topics'),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final t in cat.topics)
                    if (_query.isEmpty || t.toLowerCase().contains(_query)) SelectChip(label: t, selected: _selected.containsKey(t), showPlus: true, onTap: () => _toggle(t)),
                ]),
                const SizedBox(height: 16),
              ],
            if (_selected.isNotEmpty) ...[
              const LabeledDivider(label: 'TUNE DEPTH'),
              const SizedBox(height: 4),
              Text('${_selected.length}/5 — depth per topic', style: theme.textTheme.bodySmall),
              const SizedBox(height: 10),
              for (final e in _selected.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GlassContainer(
                    borderRadius: 16,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    showShadow: false,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(e.key, style: theme.textTheme.titleMedium?.copyWith(fontSize: 13.5))),
                        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.ink, width: 1)), child: Text(difficultyLabel(e.value).toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.ink))),
                      ]),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(999), border: Border.all(color: theme.colorScheme.outlineVariant, width: 1)),
                        child: Row(children: [
                          for (final d in difficultyLevels)
                            Expanded(child: GestureDetector(onTap: () => setState(() => _selected[e.key] = d), child: AnimatedContainer(duration: const Duration(milliseconds: 160), padding: const EdgeInsets.symmetric(vertical: 7), decoration: BoxDecoration(color: e.value == d ? AppColors.ink : Colors.transparent, borderRadius: BorderRadius.circular(999)), child: Text(difficultyLabel(d), textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: e.value == d ? Colors.white : AppColors.muted))))),
                        ]),
                      ),
                    ]),
                  ),
                ),
            ],
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
          child: Row(children: [
            Expanded(child: AppButton(label: 'Cancel', type: AppButtonType.secondary, onPressed: () => context.pop())),
            const SizedBox(width: 10),
            Expanded(child: AppButton(label: 'Save desk', icon: Icons.check_rounded, onPressed: canSave ? _save : null)),
          ]),
        ),
      ]),
    );
  }
}
