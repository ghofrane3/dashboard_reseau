import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'cache_service.dart';
import 'server_model.dart';

/// Atelier 3 : l'API d'abord, le cache local si le réseau est coupé
class DashboardRepository {
  DashboardRepository(this._dio, this._cache);
  final Dio _dio;
  final CacheService _cache;

  Future<DashboardData> load() async {
    try {
      final res = await _dio.get('/dashboard');
      final data =
          DashboardData.fromJson(Map<String, dynamic>.from(res.data as Map));
      await _cache.save(data); // on garde la dernière réponse
      return data;
    } on DioException {
      final cached = _cache.load();
      if (cached != null) return cached; // fromCache = true
      rethrow; // ni réseau, ni cache : l'écran affichera l'erreur
    }
  }
}

final repositoryProvider = Provider<DashboardRepository>(
  (ref) => DashboardRepository(
    ref.watch(dioProvider),
    ref.watch(cacheProvider),
  ),
);

/// États chargement / succès / erreur gérés par AsyncValue
class DashboardNotifier extends AsyncNotifier<DashboardData> {
  bool _busy = false;

  Future<DashboardData> _fetch() async {
    _busy = true;
    try {
      return await ref.read(repositoryProvider).load();
    } finally {
      _busy = false;
    }
  }

  @override
  Future<DashboardData> build() => _fetch();

  /// Appelé toutes les 5 s par la page et par le bouton « rafraîchir »
  Future<void> refresh() async {
    if (_busy) return; // pas de requêtes qui se chevauchent
    try {
      state = AsyncData(await _fetch());
    } catch (e, st) {
      // on garde les anciennes données à l'écran s'il y en a
      if (!state.hasValue) state = AsyncError(e, st);
    }
  }
}

final dashboardProvider =
    AsyncNotifierProvider<DashboardNotifier, DashboardData>(
  DashboardNotifier.new,
);