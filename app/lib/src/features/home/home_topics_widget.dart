// ignore_for_file: curly_braces_in_flow_control_structures
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/glass_container.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/select_chip.dart';
import '../questions/domain/quiz_question.dart';
import '../questions/domain/topic_catalog.dart';

class HomeTopicsWidget extends ConsumerStatefulWidget {
  const HomeTopicsWidget({super.key});
  @override
  ConsumerState<HomeTopicsWidget> createState() => _HomeTopicsWidgetState();
}

class _HomeTopicsWidgetState extends ConsumerState<HomeTopicsWidget> {
  List<TopicSelection> _topics = [];
  String _globalDifficulty = 'intermediate';
  bool _loading = true;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final t = await ref.read(questionsRepoProvider).loadTopics();
    if (!mounted) return;
    setState(() { _topics = t; _globalDifficulty = t.isEmpty ? 'intermediate' : t.first.difficulty; _loading = false; });
  }
  Future<void> _persist(List<TopicSelection> next) async {
    await ref.read(questionsRepoProvider).saveTopics(next);
    if (!mounted) return;
    setState(() => _topics = next);
    ref.read(questionsServiceProvider).triggerBackgroundFetchIfNeeded({});
  }
  Future<void> _removeTopic(String name) async {
    final next = _topics.where((t) => t.name != name).toList();
    if (next.length < 2) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Keep at least 2 topics')));
      return;
    }
    HapticFeedback.selectionClick();
    await _persist(next);
  }
  Future<void> _updateGlobalDifficulty(String diff) async {
    HapticFeedback.selectionClick();
    setState(() => _globalDifficulty = diff);
    await _persist(_topics.map((t) => TopicSelection(name: t.name, difficulty: diff)).toList());
  }
  void _showAddSheet() {
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _AddTopicSheet(activeTopics: _topics, onSave: (u) async { Navigator.of(context).pop(); await _persist(u); }),
    );
  }
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_loading) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader(title: 'Your desk topics', subtitle: '${_topics.length}/5 mounted'),
      const SizedBox(height: 10),
      GlassContainer(
        borderRadius: 18,
        padding: const EdgeInsets.all(14),
        showShadow: false,
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in _topics) _ActiveTopicChip(label: t.name, onRemove: () => _removeTopic(t.name)),
          GestureDetector(
            onTap: () { HapticFeedback.lightImpact(); _showAddSheet(); },
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9), decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.ink, width: 1.3), boxShadow: [BoxShadow(color: AppColors.ink, offset: const Offset(2, 2), blurRadius: 0)]), child: Row(mainAxisSize: MainAxisSize.min, children: const [Icon(Icons.add_rounded, size: 14, color: AppColors.ink), SizedBox(width: 6), Text('Add topic', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink))])),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      SectionHeader(title: 'Global depth', subtitle: 'Applies to all mounted topics'),
      const SizedBox(height: 10),
      GlassContainer(
        borderRadius: 18,
        padding: const EdgeInsets.all(6),
        showShadow: false,
        child: Row(children: [
          for (final d in difficultyLevels)
            Expanded(child: GestureDetector(onTap: () => _updateGlobalDifficulty(d), child: AnimatedContainer(duration: const Duration(milliseconds: 160), padding: const EdgeInsets.symmetric(vertical: 10), decoration: BoxDecoration(color: _globalDifficulty == d ? AppColors.ink : Colors.transparent, borderRadius: BorderRadius.circular(12)), child: Text(difficultyLabel(d), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _globalDifficulty == d ? Colors.white : (isDark ? AppColors.mutedDark : AppColors.muted)))))),
        ]),
      ),
    ]);
  }
}

class _ActiveTopicChip extends StatelessWidget {
  const _ActiveTopicChip({required this.label, required this.onRemove});
  final String label;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 14, right: 6, top: 7, bottom: 7),
      decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.ink, width: 1.2), boxShadow: [BoxShadow(color: AppColors.accent, offset: const Offset(1.5, 1.5), blurRadius: 0)]),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(width: 7),
        GestureDetector(onTap: onRemove, child: Container(width: 20, height: 20, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.14)), child: const Icon(Icons.close_rounded, size: 12, color: Colors.white))),
      ]),
    );
  }
}

class _AddTopicSheet extends ConsumerStatefulWidget {
  const _AddTopicSheet({required this.activeTopics, required this.onSave});
  final List<TopicSelection> activeTopics;
  final ValueChanged<List<TopicSelection>> onSave;
  @override
  ConsumerState<_AddTopicSheet> createState() => _AddTopicSheetState();
}

class _AddTopicSheetState extends ConsumerState<_AddTopicSheet> {
  late Set<String> _selected;
  String _query = '';
  @override
  void initState() { super.initState(); _selected = widget.activeTopics.map((t) => t.name).toSet(); }
  void _toggle(String topic) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selected.contains(topic)) _selected.remove(topic);
      else {
        if (_selected.length >= 5) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Up to 5 topics'))); return; }
        _selected.add(topic);
      }
    });
  }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return DraggableScrollableSheet(initialChildSize: 0.88, maxChildSize: 0.95, minChildSize: 0.5, expand: false, builder: (context, ctrl) => Column(children: [
      const SizedBox(height: 12),
      Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.lineStrong, borderRadius: BorderRadius.circular(999))),
      const SizedBox(height: 16),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Row(children: [Expanded(child: Text('Add topics', style: theme.textTheme.titleLarge)), Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: isDark ? AppColors.paperMutedDark : AppColors.paperMuted, borderRadius: BorderRadius.circular(999), border: Border.all(color: isDark ? AppColors.lineDark : AppColors.lineStrong, width: 1)), child: Text('${_selected.length}/5', style: theme.textTheme.labelSmall))])),
      const SizedBox(height: 12),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: TextField(decoration: InputDecoration(hintText: 'Search topics…', prefixIcon: const Icon(Icons.search_rounded, size: 18), suffixIcon: _query.isNotEmpty ? IconButton(icon: const Icon(Icons.close_rounded, size: 14), onPressed: () => setState(() => _query = '')) : null), onChanged: (v) => setState(() => _query = v.toLowerCase()))),
      const SizedBox(height: 14),
      Expanded(child: ListView(controller: ctrl, padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
        for (final cat in topicCatalog)
          if (_query.isEmpty || cat.name.toLowerCase().contains(_query) || cat.topics.any((t) => t.toLowerCase().contains(_query))) ...[
            SectionHeader(title: cat.name),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final topic in cat.topics) if (_query.isEmpty || topic.toLowerCase().contains(_query)) SelectChip(label: topic, selected: _selected.contains(topic), showPlus: !_selected.contains(topic), onTap: () => _toggle(topic))]),
            const SizedBox(height: 14),
          ],
      ])),
      Container(padding: const EdgeInsets.fromLTRB(20, 12, 20, 20), decoration: BoxDecoration(color: theme.colorScheme.surface, border: Border(top: BorderSide(color: theme.dividerColor))), child: AppButton(label: 'Save to desk', onPressed: _selected.length < 2 ? null : () { final diff = widget.activeTopics.isEmpty ? 'intermediate' : widget.activeTopics.first.difficulty; widget.onSave(_selected.map((n) => TopicSelection(name: n, difficulty: diff)).toList()); })),
    ]));
  }
}
