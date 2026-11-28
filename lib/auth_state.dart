import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

/// Les 3 étapes de l'état de connexion
enum AuthStatus { loggedOut, pendingPin, authenticated }

class AuthNotifier extends Notifier<AuthStatus> {
  @override
  AuthStatus build() => AuthStatus.loggedOut;

  /// Étape 1. Retourne null si OK, sinon le message d'erreur à afficher.
  /// Plus aucun identifiant ni PIN codé en dur dans l'application :
  /// c'est le serveur qui vérifie.
  Future<String?> login(String user, String password) async {
    try {
      final res = await ref.read(dioProvider).post(
        '/auth/login',
        data: {'username': user, 'password': password},
      );
      await ref.read(tokenStorageProvider).save(
            access: res.data['accessToken'] as String,
            refresh: res.data['refreshToken'] as String,
          );
      state = AuthStatus.pendingPin;
      return null;
    } on DioException catch (e) {
      return e.response?.statusCode == 401
          ? 'Identifiants incorrects'
          : 'Serveur injoignable';
    }
  }

  /// Étape 2 (2FA). Retourne null si OK, sinon le message d'erreur.
  Future<String?> verifyPin(String pin) async {
    try {
      await ref.read(dioProvider).post('/auth/2fa', data: {'pin': pin});
      state = AuthStatus.authenticated;
      return null;
    } on DioException catch (e) {
      return e.response?.statusCode == 422
          ? 'Code PIN invalide'
          : 'Serveur injoignable';
    }
  }

  /// Efface les jetons ET le cache : rien ne reste après la déconnexion
  Future<void> logout() async {
    ref.read(offlineSimProvider.notifier).set(false);
    await ref.read(tokenStorageProvider).clear();
    await ref.read(cacheProvider).clear();
    state = AuthStatus.loggedOut;
  }
}

final authProvider =
    NotifierProvider<AuthNotifier, AuthStatus>(AuthNotifier.new);