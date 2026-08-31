import 'package:flutter_test/flutter_test.dart';
import 'package:learnlock/src/core/db/app_database.dart';
import 'package:learnlock/src/features/analytics/data/analytics_repository.dart';
import 'package:learnlock/src/features/questions/data/questions_repository.dart';
import 'package:learnlock/src/features/questions/domain/quiz_question.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

var _qCounter = 0;
QuizQuestion makeQuestion({String topic = 'History', bool used = false}) => QuizQuestion(
      topic: topic,
      difficulty: 'beginner',
      question: 'Question about $topic at ${DateTime.now().microsecondsSinceEpoch}-${_qCounter++}?',
      choices: ['a', 'b', 'c'],
      correctIndex: 0,
      explanation: 'Because.',
      used: used,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase appDb;
  late QuestionsRepository questions;
  late AnalyticsRepository analytics;

  setUp(() async {
    appDb = AppDatabase(path: inMemoryDatabasePath);
    await appDb.database;
    questions = QuestionsRepository(appDb);
    analytics = AnalyticsRepository(appDb);
  });

  test('insertAll + usableCount + randomUnused + markUsed', () async {
    expect(await questions.usableCount(), 0);
    await questions.insertAll([makeQuestion(), makeQuestion(topic: 'Math')]);
    expect(await questions.usableCount(), 2);

    final picked = await questions.randomUnused();
    expect(picked, isNotNull);
    expect(picked!.choices.length, 3);

    await questions.markUsed(picked.id!);
    expect(await questions.usableCount(), 1);
  });

  test('randomUnused returns null on empty pool', () async {
    expect(await questions.randomUnused(), isNull);
  });

  test('analytics totals and topic stats', () async {
    await questions.insertAll(
      [makeQuestion(topic: 'History'), makeQuestion(topic: 'History'), makeQuestion(topic: 'Math')],
    );
    final all = await appDb.database.then((db) => db.query('questions'));
    final history = all.where((r) => r['topic'] == 'History').toList();

    await analytics.logAnswer(
      questionId: history[0]['id'] as int,
      topic: 'History',
      wasCorrect: true,
      attemptNo: 1,
    );
    await analytics.logAnswer(
      questionId: history[1]['id'] as int,
      topic: 'History',
      wasCorrect: false,
      attemptNo: 2,
    );
    await analytics.logEmergencyUnlock();

    final totals = await analytics.totals();
    expect(totals.answered, 2);
    expect(totals.correct, 1);
    expect(totals.wrong, 1);
    expect(totals.accuracy, closeTo(0.5, 0.001));

    expect(await analytics.emergencyCount(), 1);

    final topicStats = await analytics.topicStats();
    expect(topicStats.first.topic, 'History');
    expect(topicStats.first.answered, 2);
    expect(topicStats.first.accuracy, closeTo(0.5, 0.001));
  });
}
