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

class TopicsManagerWidget extends ConsumerStatefulWidget {
  const TopicsManagerWidget({super.key});
  @override
  ConsumerState<TopicsManagerWidget> createState() => _TopicsManagerWidgetState();
}

class _TopicsManagerWidgetState extends ConsumerState<TopicsManagerWidget> {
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
  Future<void> _remove(String name) async {
    final next = _topics.where((t) => t.name != name).toList();
    if (next.length < 2) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Keep at least 2 topics'))); return; }
    HapticFeedback.selectionClick();
    await _persist(next);
  }
  Future<void> _updateDiff(String d) async {
    HapticFeedback.selectionClick();
    setState(() => _globalDifficulty = d);
    await _persist(_topics.map((t) => TopicSelection(name: t.name, difficulty: d)).toList());
  }
  void _showSheet() {
    showModalBottomSheet<void>(context: context, isScrollControlled: true, backgroundColor: Theme.of(context).colorScheme.surface, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))), builder: (_) => _AddSheet(active: _topics, onSave: (u) async { Navigator.of(context).pop(); await _persist(u); }));
  }
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_loading) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader(title: 'Your topics', subtitle: '${_topics.length}/5 on desk'),
      const SizedBox(height: 10),
      GlassContainer(borderRadius: 18, padding: const EdgeInsets.all(14), showShadow: false, child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final t in _topics) _ActiveChip(label: t.name, onRemove: () => _remove(t.name)),
        GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            _showSheet();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.ink, width: 1.3),
              boxShadow: [BoxShadow(color: AppColors.ink, offset: const Offset(2, 2), blurRadius: 0)],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: const [
              Icon(Icons.add_rounded, size: 14, color: AppColors.ink),
              SizedBox(width: 6),
              Text('Add', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink)),
            ]),
          ),
        ),
      ])),
      const SizedBox(height: 16),
      SectionHeader(title: 'Depth', subtitle: 'Applies to all'),
      const SizedBox(height: 10),
      GlassContainer(borderRadius: 18, padding: const EdgeInsets.all(6), showShadow: false, child: Row(children: [for (final d in difficultyLevels) Expanded(child: GestureDetector(onTap: () => _updateDiff(d), child: AnimatedContainer(duration: const Duration(milliseconds: 160), padding: const EdgeInsets.symmetric(vertical: 10), decoration: BoxDecoration(color: _globalDifficulty == d ? AppColors.ink : Colors.transparent, borderRadius: BorderRadius.circular(12)), child: Text(difficultyLabel(d), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _globalDifficulty == d ? Colors.white : (isDark ? AppColors.mutedDark : AppColors.muted))))))]),
      ),
    ]);
  }
}

class _ActiveChip extends StatelessWidget {
  const _ActiveChip({required this.label, required this.onRemove});
  final String label;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.only(left: 14, right: 6, top: 7, bottom: 7), decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(999)), child: Row(mainAxisSize: MainAxisSize.min, children: [Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)), const SizedBox(width: 7), GestureDetector(onTap: onRemove, child: Container(width: 20, height: 20, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.14)), child: const Icon(Icons.close_rounded, size: 12, color: Colors.white)))]));
}

class _AddSheet extends ConsumerStatefulWidget {
  const _AddSheet({required this.active, required this.onSave});
  final List<TopicSelection> active;
  final ValueChanged<List<TopicSelection>> onSave;
  @override
  ConsumerState<_AddSheet> createState() => _AddSheetState();
}
class _AddSheetState extends ConsumerState<_AddSheet> {
  late Set<String> _sel;
  String _q = '';
  @override
  void initState() { super.initState(); _sel = widget.active.map((t) => t.name).toSet(); }
  void _tog(String t) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_sel.contains(t)) _sel.remove(t);
      else { if (_sel.length >= 5) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Up to 5 topics'))); return; } _sel.add(t); }
    });
  }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DraggableScrollableSheet(initialChildSize: 0.88, maxChildSize: 0.95, minChildSize: 0.5, expand: false, builder: (context, ctrl) => Column(children: [
      const SizedBox(height: 12),
      Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.lineStrong, borderRadius: BorderRadius.circular(999))),
      const SizedBox(height: 16),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Row(children: [Expanded(child: Text('Add topics', style: theme.textTheme.titleLarge)), Text('${_sel.length}/5', style: theme.textTheme.bodySmall)])),
      const SizedBox(height: 12),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: TextField(decoration: InputDecoration(hintText: 'Search…', prefixIcon: const Icon(Icons.search_rounded, size: 18), suffixIcon: _q.isNotEmpty ? IconButton(icon: const Icon(Icons.close_rounded, size: 14), onPressed: () => setState(() => _q = '')) : null), onChanged: (v) => setState(() => _q = v.toLowerCase()))),
      const SizedBox(height: 14),
      Expanded(child: ListView(controller: ctrl, padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
        for (final cat in topicCatalog) if (_q.isEmpty || cat.name.toLowerCase().contains(_q) || cat.topics.any((t) => t.toLowerCase().contains(_q))) ...[SectionHeader(title: cat.name), const SizedBox(height: 8), Wrap(spacing: 8, runSpacing: 8, children: [for (final t in cat.topics) if (_q.isEmpty || t.toLowerCase().contains(_q)) SelectChip(label: t, selected: _sel.contains(t), showPlus: !_sel.contains(t), onTap: () => _tog(t))]), const SizedBox(height: 14)],
      ])),
      Container(padding: const EdgeInsets.fromLTRB(20, 12, 20, 20), decoration: BoxDecoration(color: theme.colorScheme.surface, border: Border(top: BorderSide(color: theme.dividerColor))), child: AppButton(label: 'Save to desk', onPressed: _sel.length < 2 ? null : () { final diff = widget.active.isEmpty ? 'intermediate' : widget.active.first.difficulty; widget.onSave(_sel.map((n) => TopicSelection(name: n, difficulty: diff)).toList()); })),
    ]));
  }
}
