import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_state.dart';
import 'cache_service.dart';
import 'fake_api.dart';
import 'server_model.dart';
import 'token_storage.dart';

const kBaseUrl = 'https://api.monitoring.local';

// ---------------------------------------------------------------------------
// Journal réseau (atelier 3)
// ---------------------------------------------------------------------------

/// Garde les dernières lignes du journal, affichées dans le dashboard
class LogNotifier extends Notifier<List<String>> {
  @override
  List<String> build() => [];

  void add(String line) {
    final entry = '${formatTime(DateTime.now())}  $line';
    // microtask : on ne modifie jamais un provider pendant une construction
    Future.microtask(() => state = [entry, ...state].take(40).toList());
  }
}

/// Intercepteur qui journalise requêtes et erreurs.
/// Atelier 4 : on n'écrit JAMAIS le corps (mot de passe, PIN) ni les en-têtes
/// (jeton) : seulement méthode, chemin, code et durée.
class AppLogInterceptor extends Interceptor {
  AppLogInterceptor(this.log);
  final void Function(String) log;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra['t0'] = DateTime.now().millisecondsSinceEpoch;
    log('→ ${options.method} ${options.path}');
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final t0 = response.requestOptions.extra['t0'] as int?;
    final ms = t0 == null ? 0 : DateTime.now().millisecondsSinceEpoch - t0;
    log('← ${response.statusCode} ${response.requestOptions.path} ($ms ms)');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final code = err.response?.statusCode ?? err.type.name;
    log('✗ $code ${err.requestOptions.path}');
    handler.next(err);
  }
}

// ---------------------------------------------------------------------------
// JWT : ajout du jeton + renouvellement automatique (atelier 4)
// ---------------------------------------------------------------------------

class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.dio,
    required this.refreshDio,
    required this.tokens,
    required this.onSessionExpired,
  });

  final Dio dio; // client principal (pour rejouer la requête)
  final Dio refreshDio; // client séparé pour /auth/refresh (évite une boucle)
  final TokenStorage tokens;
  final void Function() onSessionExpired;

  /// Si plusieurs requêtes reçoivent un 401 en même temps,
  /// un seul renouvellement est lancé et tout le monde l'attend.
  Future<bool>? _refreshing;

  static bool _isPublic(String path) =>
      path == '/auth/login' || path == '/auth/refresh';

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isPublic(options.path)) {
      final token = await tokens.accessToken;
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final req = err.requestOptions;
    final is401 = err.response?.statusCode == 401;

    // On ne traite que le 401 d'une route protégée, et une seule fois
    if (!is401 || _isPublic(req.path) || req.extra['retried'] == true) {
      return handler.next(err);
    }

    final bool refreshed;
    try {
      refreshed =
          await (_refreshing ??= _refresh().whenComplete(() => _refreshing = null));
    } on DioException {
      return handler.next(err); // problème réseau : ce n'est pas une expiration
    }

    if (!refreshed) {
      onSessionExpired(); // refresh token refusé : retour au login
      return handler.next(err);
    }

    // Jeton renouvelé : on rejoue la requête de façon contrôlée (1 seule fois)
    final token = await tokens.accessToken;
    req.headers['Authorization'] = 'Bearer $token';
    req.extra['retried'] = true;
    try {
      handler.resolve(await dio.fetch(req));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  /// true = nouveaux jetons enregistrés, false = refresh token refusé (401)
  Future<bool> _refresh() async {
    final refreshToken = await tokens.refreshToken;
    if (refreshToken == null) return false;
    try {
      final res = await refreshDio
          .post('/auth/refresh', data: {'refreshToken': refreshToken});
      await tokens.save(
        access: res.data['accessToken'] as String,
        refresh: res.data['refreshToken'] as String,
      );
      return true;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) return false;
      rethrow;
    }
  }
}

// ---------------------------------------------------------------------------
// Providers Riverpod
// ---------------------------------------------------------------------------

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final cacheProvider = Provider<CacheService>((ref) => CacheService());

final logProvider =
    NotifierProvider<LogNotifier, List<String>>(LogNotifier.new);

/// Bouton « simuler une coupure réseau »
class OfflineSimNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => set(!state);

  void set(bool value) {
    FakeApiAdapter.offline = value;
    state = value;
  }
}

final offlineSimProvider =
    NotifierProvider<OfflineSimNotifier, bool>(OfflineSimNotifier.new);

final dioProvider = Provider<Dio>((ref) {
  final adapter = FakeApiAdapter();
  final log = ref.read(logProvider.notifier).add;
  final tokens = ref.read(tokenStorageProvider);

  Dio create() => Dio(
        BaseOptions(
          baseUrl: kBaseUrl,
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      )..httpClientAdapter = adapter; // <- à supprimer avec une vraie API

  final refreshDio = create()..interceptors.add(AppLogInterceptor(log));
  final dio = create();
  dio.interceptors.addAll([
    AppLogInterceptor(log),
    AuthInterceptor(
      dio: dio,
      refreshDio: refreshDio,
      tokens: tokens,
      onSessionExpired: () => ref.read(authProvider.notifier).logout(),
    ),
  ]);
  return dio;
});