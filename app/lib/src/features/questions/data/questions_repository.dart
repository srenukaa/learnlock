import 'package:sqflite/sqflite.dart';

import '../../../core/db/app_database.dart';
import '../domain/quiz_question.dart';

class QuestionsRepository {
  QuestionsRepository(this._db);

  final AppDatabase _db;

  Future<void> insertAll(List<QuizQuestion> questions) async {
    if (questions.isEmpty) return;
    final db = await _db.database;
    // Deduplicate by lower-cased question text against existing DB rows
    // and within the incoming batch — ensures every presented question is
    // text-unique, so users never see the same wording twice even if IDs differ.
    final existingRows = await db.rawQuery('SELECT question FROM questions');
    final existingTexts = existingRows
        .map((r) => (r['question'] as String).trim().toLowerCase())
        .toSet();
    final seenInBatch = <String>{};
    final batch = db.batch();
    var inserted = 0;
    for (final q in questions) {
      final key = q.question.trim().toLowerCase();
      if (existingTexts.contains(key) || !seenInBatch.add(key)) {
        continue; // skip duplicate wording
      }
      batch.insert('questions', q.toMap());
      inserted++;
    }
    if (inserted == 0) return;
    await batch.commit(noResult: true);
  }

  Future<int> usableCount() async {
    final db = await _db.database;
    return Sqflite.firstIntValue(
          await db
              .rawQuery('SELECT COUNT(*) AS c FROM questions WHERE used = 0'),
        ) ??
        0;
  }

  Future<QuizQuestion?> randomUnused() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT * FROM questions WHERE used = 0 ORDER BY RANDOM() LIMIT 1',
    );
    return rows.isEmpty ? null : QuizQuestion.fromMap(rows.first);
  }

  /// Strict plan: fetch a random unused question from the user's already
  /// selected categories (topics table). Falls back to any unused question.
  Future<QuizQuestion?> randomUnusedFromSelectedCategories() async {
    final db = await _db.database;
    final topicRows = await db.query('topics', columns: ['name']);
    final topics = topicRows.map((r) => r['name'] as String).toList();
    if (topics.isNotEmpty) {
      final placeholders = List.filled(topics.length, '?').join(',');
      final rows = await db.rawQuery(
        'SELECT * FROM questions WHERE used = 0 AND topic IN ($placeholders) ORDER BY RANDOM() LIMIT 1',
        topics,
      );
      if (rows.isNotEmpty) return QuizQuestion.fromMap(rows.first);
    }
    return randomUnused();
  }

  // ---- Strict anti-repeat + background batch (seen_question_ids) ----

  Future<int> unseenCount(Set<int> seenIds) async {
    final db = await _db.database;
    if (seenIds.isEmpty) {
      return Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) AS c FROM questions'),
          ) ??
          0;
    }
    final placeholders = List.filled(seenIds.length, '?').join(',');
    return Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) AS c FROM questions WHERE id NOT IN ($placeholders)',
            seenIds.toList(),
          ),
        ) ??
        0;
  }

  /// Topic-aware unseen count for the currently selected topics.
  Future<int> unseenCountForSelectedTopics(Set<int> seenIds) async {
    final db = await _db.database;
    final topicRows = await db.query('topics', columns: ['name']);
    final topics = topicRows.map((r) => r['name'] as String).toList();
    if (topics.isEmpty) return unseenCount(seenIds);
    final topicPH = List.filled(topics.length, '?').join(',');
    if (seenIds.isEmpty) {
      return Sqflite.firstIntValue(
            await db.rawQuery(
              'SELECT COUNT(*) AS c FROM questions WHERE topic IN ($topicPH)',
              topics,
            ),
          ) ??
          0;
    }
    final seenPH = List.filled(seenIds.length, '?').join(',');
    return Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) AS c FROM questions WHERE topic IN ($topicPH) AND id NOT IN ($seenPH)',
            [...topics, ...seenIds],
          ),
        ) ??
        0;
  }

  Future<QuizQuestion?> fetchNextUnseen(Set<int> seenIds) async {
    final db = await _db.database;
    if (seenIds.isEmpty) {
      final rows = await db.rawQuery(
        'SELECT * FROM questions ORDER BY RANDOM() LIMIT 1',
      );
      return rows.isEmpty ? null : QuizQuestion.fromMap(rows.first);
    }
    final placeholders = List.filled(seenIds.length, '?').join(',');
    final rows = await db.rawQuery(
      'SELECT * FROM questions WHERE id NOT IN ($placeholders) ORDER BY RANDOM() LIMIT 1',
      seenIds.toList(),
    );
    return rows.isEmpty ? null : QuizQuestion.fromMap(rows.first);
  }

  Future<QuizQuestion?> fetchNextUnseenFromTopics(
    Set<int> seenIds,
    List<String> topics,
  ) async {
    if (topics.isEmpty) return fetchNextUnseen(seenIds);
    final db = await _db.database;
    final topicPlaceholders = List.filled(topics.length, '?').join(',');
    if (seenIds.isEmpty) {
      final rows = await db.rawQuery(
        'SELECT * FROM questions WHERE topic IN ($topicPlaceholders) ORDER BY RANDOM() LIMIT 1',
        topics,
      );
      if (rows.isNotEmpty) return QuizQuestion.fromMap(rows.first);
      return fetchNextUnseen(seenIds);
    }
    final seenPlaceholders = List.filled(seenIds.length, '?').join(',');
    final rows = await db.rawQuery(
      'SELECT * FROM questions WHERE topic IN ($topicPlaceholders) AND id NOT IN ($seenPlaceholders) ORDER BY RANDOM() LIMIT 1',
      [...topics, ...seenIds],
    );
    if (rows.isNotEmpty) return QuizQuestion.fromMap(rows.first);
    return fetchNextUnseen(seenIds);
  }

  Future<void> markUsed(int id) async {
    final db = await _db.database;
    await db.update(
      'questions',
      {'used': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> markSeen(int id) => markUsed(id);

  Future<Set<int>> loadSeenIds() async {
    final db = await _db.database;
    final rows = await db.rawQuery('SELECT id FROM questions WHERE used = 1');
    return rows.map((r) => r['id'] as int).toSet();
  }

  /// Strict unified fetch — reads LATEST selectedTopics from global state
  /// (topics table) every call. Never repeats (id NOT IN seenIds).
  /// Falls back to ANY unseen if no match for selected topics, so fallback
  /// seed questions never cause "No questions for your topics yet" dead-end.
  Future<QuizQuestion?> fetchNextQuestion(Set<int> seenIds) async {
    final db = await _db.database;
    final topicRows = await db.query('topics', columns: ['name']);
    final latestTopics = topicRows.map((r) => r['name'] as String).toList();
    // If no topics yet (fresh install before onboarding completes), fall back
    // to any unseen so lock never dead-ends.
    if (latestTopics.isEmpty) return fetchNextUnseen(seenIds);
    final topicPH = List.filled(latestTopics.length, '?').join(',');
    if (seenIds.isEmpty) {
      final rows = await db.rawQuery(
        'SELECT * FROM questions WHERE topic IN ($topicPH) ORDER BY RANDOM() LIMIT 1',
        latestTopics,
      );
      if (rows.isNotEmpty) return QuizQuestion.fromMap(rows.first);
      // Fallback: selected topics have no questions yet (seed mismatch or backend
      // batch still in flight) — return any unseen so quiz stays usable.
      return fetchNextUnseen(seenIds);
    }
    final seenPH = List.filled(seenIds.length, '?').join(',');
    final rows = await db.rawQuery(
      'SELECT * FROM questions WHERE topic IN ($topicPH) AND id NOT IN ($seenPH) ORDER BY RANDOM() LIMIT 1',
      [...latestTopics, ...seenIds],
    );
    if (rows.isNotEmpty) return QuizQuestion.fromMap(rows.first);
    // Fallback chain: topic-filtered empty → any unseen → truly empty
    return fetchNextUnseen(seenIds);
  }

  Future<void> saveTopics(List<TopicSelection> topics) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await txn.delete('topics');
      final batch = txn.batch();
      for (final t in topics) {
        batch.insert('topics', {'name': t.name, 'difficulty': t.difficulty});
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<TopicSelection>> loadTopics() async {
    final db = await _db.database;
    final rows = await db.query('topics');
    return rows
        .map((r) => TopicSelection(
              name: r['name'] as String,
              difficulty: r['difficulty'] as String,
            ))
        .toList();
  }
}
