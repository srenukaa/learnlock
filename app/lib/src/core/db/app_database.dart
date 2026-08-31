import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase({this.path});

  final String? path;
  static AppDatabase? _instance;

  static AppDatabase get instance => _instance ??= AppDatabase();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final db = path != null
        ? await openDatabase(path!, singleInstance: false)
        : await openDatabase(p.join(await getDatabasesPath(), 'learnlock.db'));
    _db = db;
    await _migrate(db);
    return db;
  }

  Future<void> _migrate(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS topics (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        difficulty TEXT NOT NULL CHECK (difficulty IN ('beginner','intermediate','advanced'))
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS selected_apps (
        package_name TEXT PRIMARY KEY,
        app_name TEXT NOT NULL,
        is_locked INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS questions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        topic TEXT NOT NULL,
        difficulty TEXT NOT NULL CHECK (difficulty IN ('beginner','intermediate','advanced')),
        question TEXT NOT NULL,
        choices_json TEXT NOT NULL,
        correct_index INTEGER NOT NULL,
        explanation TEXT NOT NULL,
        used INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_questions_usable ON questions(used, topic, difficulty)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS answers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        question_id INTEGER NOT NULL,
        topic TEXT NOT NULL,
        was_correct INTEGER NOT NULL,
        attempt_no INTEGER NOT NULL,
        answered_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS emergency_unlocks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        granted_at INTEGER NOT NULL,
        duration_minutes INTEGER NOT NULL DEFAULT 5
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    // One-time normalization: legacy fallback topics (Science/Math/Language/Python/AI)
    // from v1 assets did not match catalog; migrate them so old DBs recover.
    // Runs idempotently — updates 0 rows when already clean.
    try {
      await db.rawUpdate("UPDATE questions SET topic='Biology' WHERE topic='Science'");
      await db.rawUpdate("UPDATE questions SET topic='Algebra' WHERE topic='Math'");
      await db.rawUpdate("UPDATE questions SET topic='English' WHERE topic='Language'");
      await db.rawUpdate("UPDATE questions SET topic='Programming' WHERE topic='Python'");
      await db.rawUpdate("UPDATE questions SET topic='AI & ML' WHERE topic='AI'");
    } catch (_) {}
    // Fix duplicate topic groups caused by AI returning "Topic (beginner)" despite
    // verbatim prompt — strip trailing difficulty suffix in both tables.
    try {
      final qRows = await db.rawQuery('SELECT DISTINCT topic FROM questions');
      for (final r in qRows) {
        final raw = r['topic'] as String;
        final norm = raw.replaceAll(RegExp(r'\s*\((beginner|intermediate|advanced)\)\s*$', caseSensitive: false), '').trim();
        if (norm != raw && norm.isNotEmpty) {
          await db.rawUpdate('UPDATE questions SET topic = ? WHERE topic = ?', [norm, raw]);
        }
      }
      final aRows = await db.rawQuery('SELECT DISTINCT topic FROM answers');
      for (final r in aRows) {
        final raw = r['topic'] as String;
        final norm = raw.replaceAll(RegExp(r'\s*\((beginner|intermediate|advanced)\)\s*$', caseSensitive: false), '').trim();
        if (norm != raw && norm.isNotEmpty) {
          await db.rawUpdate('UPDATE answers SET topic = ? WHERE topic = ?', [norm, raw]);
        }
      }
    } catch (_) {}
  }
}
