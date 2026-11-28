import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Atelier 4 : les jetons vont dans flutter_secure_storage
/// (Keychain iOS, Keystore Android), jamais dans SharedPreferences.
class TokenStorage {
  static const _storage = FlutterSecureStorage();
  static const _accessKey = 'access_token';
  static const _refreshKey = 'refresh_token';

  Future<void> save({required String access, required String refresh}) async {
    await _storage.write(key: _accessKey, value: access);
    await _storage.write(key: _refreshKey, value: refresh);
  }

  Future<String?> get accessToken => _storage.read(key: _accessKey);
  Future<String?> get refreshToken => _storage.read(key: _refreshKey);

  Future<void> clear() => _storage.deleteAll();
}