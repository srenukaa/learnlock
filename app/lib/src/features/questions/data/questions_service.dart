import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../../core/settings/settings_store.dart';
import '../domain/quiz_question.dart';
import 'questions_repository.dart';

class QuestionsService {
  QuestionsService({
    required this.dio,
    required this.settings,
    required this.questionsRepo,
  });

  final Dio dio;
  final SettingsStore settings;
  final QuestionsRepository questionsRepo;

  static const pollInterval = Duration(seconds: 3);
  static const maxPollDuration = Duration(minutes: 4);

  bool _refillInFlight = false;

  Future<bool> generateAndStore(
    List<TopicSelection> topics, {
    int count = 30,
  }) async {
    final baseUrl = await settings.backendUrl();
    final res = await dio.post<Map<String, dynamic>>(
      '$baseUrl/v1/questions/generate',
      data: {
        'topics': topics.map((t) => t.toJson()).toList(),
        'count': count,
      },
    );
    final jobId = res.data?['job_id'] as String?;
    if (jobId == null) return false;

    final deadline = DateTime.now().add(maxPollDuration);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(pollInterval);
      final job = await dio.get<Map<String, dynamic>>('$baseUrl/v1/jobs/$jobId');
      final status = job.data?['status'] as String?;
      if (status == 'done') {
        final raw = job.data?['questions'] as List<Object?>? ?? [];
        final questions = raw
            .map((q) => QuizQuestion.fromApiJson(q as Map<String, dynamic>))
            .toList();
        await questionsRepo.insertAll(questions);
        return questions.isNotEmpty;
      }
      if (status == 'failed') return false;
    }
    return false;
  }

  Future<void> seedFallback({bool force = false}) async {
    if (!force) {
      final usable = await questionsRepo.usableCount();
      if (usable > 0) return;
    }
    final raw = await rootBundle.loadString('assets/fallback_questions.json');
    final list = jsonDecode(raw) as List<Object?>;
    final questions = list
        .map((q) => QuizQuestion.fromApiJson(q as Map<String, dynamic>))
        .toList();
    await questionsRepo.insertAll(questions);
  }

  Future<void> refillIfNeeded() async {
    if (_refillInFlight) return;
    final usable = await questionsRepo.usableCount();
    if (usable >= SettingsStore.lowStockThreshold) return;
    _refillInFlight = true;
    try {
      final topics = await questionsRepo.loadTopics();
      if (topics.isEmpty) {
        await seedFallback();
        return;
      }
      await generateAndStore(topics, count: 30);
    } catch (_) {
      // Silent: offline or backend unavailable; retried on next trigger.
    } finally {
      _refillInFlight = false;
    }
  }

  // ---- Strict: Never Repeat + Background Batch (seen_question_ids) ----

  /// Call after every question is shown. If unseen <=5, fires a silent
  /// background fetch for 50 new questions and appends to DB. Never clears
  /// the seen list.
  void triggerBackgroundFetchIfNeeded(Set<int> seenIds) {
    // Fire-and-forget — never block the quiz UI.
    unawaited(_checkAndFetchInBackground(seenIds));
  }

  Future<void> _checkAndFetchInBackground(Set<int> seenIds) async {
    if (_refillInFlight) return;
    // Use topic-aware count if topics exist, else total. Fallback-to-any fix
    // means total>5 would hide topic exhaustion, so check topic-specific first.
    final topicUnseen = await questionsRepo.unseenCountForSelectedTopics(seenIds);
    final totalUnseen = await questionsRepo.unseenCount(seenIds);
    // Trigger when EITHER topic pool or total pool is low
    if (topicUnseen > 5 && totalUnseen > 5) return;
    _refillInFlight = true;
    try {
      final topics = await questionsRepo.loadTopics();
      if (topics.isEmpty) return;
      // Silent append — do not clear seenIds, do not freeze UI
      await generateAndStore(topics, count: 50);
    } catch (_) {
      // Silent fail — will retry on next trigger
    } finally {
      _refillInFlight = false;
    }
  }
}
