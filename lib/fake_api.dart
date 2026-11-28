import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Faux serveur : Dio l'appelle comme une vraie API REST, mais la réponse est
/// fabriquée ici. Pour passer à une vraie API, supprime simplement la ligne
/// `httpClientAdapter = adapter` dans api_client.dart et change le baseUrl.
///
/// Routes :
///   POST /auth/login    {username, password} -> {accessToken, refreshToken}
///   POST /auth/refresh  {refreshToken}       -> nouveaux jetons
///   POST /auth/2fa      {pin}                -> 200 ou 422
///   GET  /dashboard                          -> serveurs, historiques, alertes
class FakeApiAdapter implements HttpClientAdapter {
  /// Interrupteur « coupure réseau » (bouton wifi du dashboard)
  static bool offline = false;

  /// Court exprès : on voit le rafraîchissement du JWT toutes les 30 s
  static const accessLifetime = Duration(seconds: 30);
  static const refreshLifetime = Duration(minutes: 10);

  static const _validPin = '1234';
  static const _names = ['Server-1', 'Server-2', 'Server-3', 'Server-4'];
  static const _downIndex = 2; // Server-3 est toujours hors service

  final _rand = Random();

  String? _access;
  String? _refresh;
  DateTime _accessExp = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _refreshExp = DateTime.fromMillisecondsSinceEpoch(0);
  bool _twoFaDone = false;

  final _cpu = [35, 85, 0, 20];
  final _ram = [50, 70, 0, 40];
  final _cpuHist = <double>[30, 35, 32, 50, 45, 60, 55, 70, 65, 80];
  final _ramHist = <double>[40, 42, 45, 44, 50, 55, 53, 60, 62, 70];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // Latence réseau simulée
    await Future.delayed(Duration(milliseconds: 300 + _rand.nextInt(500)));

    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: 'Pas de connexion réseau',
      );
    }

    final path = options.path;
    final body = options.data is Map ? options.data as Map : const {};

    // --- Routes publiques ---
    if (path == '/auth/login') {
      if (body['username'] == 'admin' && body['password'] == 'admin123') {
        _twoFaDone = false;
        return _json(_issueTokens());
      }
      return _json({'error': 'invalid_credentials'}, 401);
    }

    if (path == '/auth/refresh') {
      final ok = _refresh != null &&
          body['refreshToken'] == _refresh &&
          DateTime.now().isBefore(_refreshExp);
      return ok
          ? _json(_issueTokens())
          : _json({'error': 'invalid_refresh_token'}, 401);
    }

    // --- Routes protégées : il faut un JWT valide ---
    final valid = _access != null &&
        options.headers['Authorization'] == 'Bearer $_access' &&
        DateTime.now().isBefore(_accessExp);
    if (!valid) return _json({'error': 'token_expired'}, 401);

    if (path == '/auth/2fa') {
      if (body['pin'] == _validPin) {
        _twoFaDone = true;
        return _json({'ok': true});
      }
      return _json({'error': 'invalid_pin'}, 422);
    }

    if (path == '/dashboard') {
      if (!_twoFaDone) return _json({'error': '2fa_required'}, 403);
      return _json(_nextSnapshot());
    }

    return _json({'error': 'not_found'}, 404);
  }

  Map<String, dynamic> _issueTokens() {
    final now = DateTime.now();
    _access = 'access-${_rand.nextInt(0x7FFFFFFF).toRadixString(16)}';
    _refresh = 'refresh-${_rand.nextInt(0x7FFFFFFF).toRadixString(16)}';
    _accessExp = now.add(accessLifetime);
    _refreshExp = now.add(refreshLifetime);
    return {'accessToken': _access, 'refreshToken': _refresh};
  }

  /// Fait évoluer les valeurs à chaque appel : le dashboard « vit »
  Map<String, dynamic> _nextSnapshot() {
    final servers = <Map<String, dynamic>>[];
    final alerts = <String>[];
    var upCount = 0, cpuSum = 0, ramSum = 0;

    for (var i = 0; i < _names.length; i++) {
      final isDown = i == _downIndex;

      if (!isDown) {
        _cpu[i] = (_cpu[i] + _rand.nextInt(21) - 10).clamp(5, 98).toInt();
        _ram[i] = (_ram[i] + _rand.nextInt(11) - 5).clamp(10, 95).toInt();
        upCount++;
        cpuSum += _cpu[i];
        ramSum += _ram[i];
      }

      final status = isDown ? 'down' : (_cpu[i] > 80 ? 'warning' : 'ok');
      if (isDown) {
        alerts.add('${_names[i]} : ne répond plus');
      } else if (_cpu[i] > 80) {
        alerts.add('${_names[i]} : CPU au-dessus de 80%');
      }

      servers.add({
        'name': _names[i],
        'status': status,
        'cpu': _cpu[i],
        'ram': _ram[i],
      });
    }

    _cpuHist.add(cpuSum / upCount);
    _ramHist.add(ramSum / upCount);
    if (_cpuHist.length > 10) _cpuHist.removeAt(0);
    if (_ramHist.length > 10) _ramHist.removeAt(0);

    return {
      'servers': servers,
      'cpuHistory': _cpuHist,
      'ramHistory': _ramHist,
      'alerts': alerts,
    };
  }

  ResponseBody _json(Object body, [int status = 200]) {
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}