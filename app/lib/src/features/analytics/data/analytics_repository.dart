import 'package:sqflite/sqflite.dart';

import '../../../core/db/app_database.dart';
import '../../questions/domain/quiz_question.dart';

class AnalyticsRepository {
  AnalyticsRepository(this._db);

  final AppDatabase _db;

  Future<void> logAnswer({
    required int questionId,
    required String topic,
    required bool wasCorrect,
    required int attemptNo,
  }) async {
    final db = await _db.database;
    await db.insert('answers', {
      'question_id': questionId,
      'topic': normalizeTopicName(topic),
      'was_correct': wasCorrect ? 1 : 0,
      'attempt_no': attemptNo,
      'answered_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> logEmergencyUnlock({int durationMinutes = 5}) async {
    final db = await _db.database;
    await db.insert('emergency_unlocks', {
      'granted_at': DateTime.now().millisecondsSinceEpoch,
      'duration_minutes': durationMinutes,
    });
  }

  Future<AnswerStats> totals() async {
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT COUNT(*) AS answered,
             COALESCE(SUM(was_correct), 0) AS correct
      FROM answers
    ''');
    final answered = Sqflite.firstIntValue(rows) ?? 0;
    final correct = (rows.first['correct'] as int?) ?? 0;
    return AnswerStats(
      answered: answered,
      correct: correct,
      wrong: answered - correct,
    );
  }

  Future<int> emergencyCount() async {
    final db = await _db.database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) AS c FROM emergency_unlocks'),
        ) ??
        0;
  }

  Future<List<TopicStat>> topicStats() async {
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT topic,
             COUNT(*) AS answered,
             COALESCE(SUM(was_correct), 0) AS correct
      FROM answers
      GROUP BY topic
      ORDER BY answered DESC
    ''');
    // Merge duplicate groups caused by legacy "Topic (beginner)" suffix.
    final merged = <String, TopicStat>{};
    for (final r in rows) {
      final rawTopic = r['topic'] as String;
      final key = normalizeTopicName(rawTopic).toLowerCase();
      final answered = (r['answered'] as int?) ?? 0;
      final correct = (r['correct'] as int?) ?? 0;
      // Preserve display name as normalized (no suffix) with original casing
      final display = normalizeTopicName(rawTopic);
      final existing = merged[key];
      if (existing == null) {
        merged[key] = TopicStat(topic: display, answered: answered, correct: correct);
      } else {
        merged[key] = TopicStat(
          topic: existing.topic,
          answered: existing.answered + answered,
          correct: existing.correct + correct,
        );
      }
    }
    final list = merged.values.toList()..sort((a, b) => b.answered.compareTo(a.answered));
    return list;
  }

  Future<List<DailyStat>> lastSevenDays() async {
    final db = await _db.database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
    final rows = await db.rawQuery('''
      SELECT answered_at, was_correct FROM answers WHERE answered_at >= ?
    ''', [start.millisecondsSinceEpoch]);
    return List.generate(7, (index) {
      final day = start.add(Duration(days: index));
      final dayStart = day.millisecondsSinceEpoch;
      final dayEnd = day.add(const Duration(days: 1)).millisecondsSinceEpoch;
      final entries = rows.where((r) {
        final time = r['answered_at'] as int;
        return time >= dayStart && time < dayEnd;
      });
      final answered = entries.length;
      final correct = entries.where((r) => (r['was_correct'] as int) == 1).length;
      return DailyStat(day: day, answered: answered, correct: correct);
    });
  }
}

class AnswerStats {
  const AnswerStats({
    required this.answered,
    required this.correct,
    required this.wrong,
  });

  final int answered;
  final int correct;
  final int wrong;

  double get accuracy => answered == 0 ? 0 : correct / answered;
}

class TopicStat {
  const TopicStat({
    required this.topic,
    required this.answered,
    required this.correct,
  });

  final String topic;
  final int answered;
  final int correct;

  double get accuracy => answered == 0 ? 0 : correct / answered;
}

class DailyStat {
  const DailyStat({required this.day, required this.answered, required this.correct});
  final DateTime day;
  final int answered;
  final int correct;
}
