import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../db/app_database.dart';
import '../native/native_bridge.dart';
import '../settings/settings_store.dart';
import '../../features/analytics/data/analytics_repository.dart';
import '../../features/apps/data/apps_repository.dart';
import '../../features/questions/data/questions_repository.dart';
import '../../features/questions/data/questions_service.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) => AppDatabase.instance);

final questionsRepoProvider = Provider<QuestionsRepository>(
    (ref) => QuestionsRepository(ref.watch(appDatabaseProvider)));

final analyticsRepoProvider = Provider<AnalyticsRepository>(
    (ref) => AnalyticsRepository(ref.watch(appDatabaseProvider)));

final appsRepoProvider =
    Provider<AppsRepository>((ref) => AppsRepository(ref.watch(appDatabaseProvider)));

final settingsStoreProvider = Provider<SettingsStore>((ref) => SettingsStore());

final nativeProvider = Provider<NativeActions>((ref) => NativeBridge());

final questionsServiceProvider = Provider<QuestionsService>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
  return QuestionsService(
    dio: dio,
    settings: ref.watch(settingsStoreProvider),
    questionsRepo: ref.watch(questionsRepoProvider),
  );
});

final refreshTickProvider = StateProvider<int>((ref) => 0);

final navIndexProvider = StateProvider<int>((ref) => 0);
