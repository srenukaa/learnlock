import '../../../core/db/app_database.dart';
import '../../../core/native/native_bridge.dart';

class AppsRepository {
  AppsRepository(this._db);

  final AppDatabase _db;

  Future<void> saveSelectedApps(List<InstalledApp> apps) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await txn.delete('selected_apps');
      final batch = txn.batch();
      for (final app in apps) {
        batch.insert('selected_apps', {
          'package_name': app.packageName,
          'app_name': app.label,
          'is_locked': 1,
        });
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<InstalledApp>> selectedApps() async {
    final db = await _db.database;
    final rows = await db.query('selected_apps', where: 'is_locked = 1');
    return rows
        .map((r) => InstalledApp(
              packageName: r['package_name'] as String,
              label: r['app_name'] as String,
            ))
        .toList();
  }

  Future<Set<String>> lockedPackages() async {
    final apps = await selectedApps();
    return apps.map((a) => a.packageName).toSet();
  }
}
