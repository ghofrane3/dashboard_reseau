import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

import 'server_model.dart';

/// Atelier 3 : dernière réponse de l'API conservée avec Hive.
/// On stocke le JSON sous forme de texte : pas besoin d'adaptateur Hive.
class CacheService {
  static const _boxName = 'cache';
  static const _key = 'dashboard';

  /// À appeler une fois dans main() avant runApp
  static Future<void> init() async {
    await Hive.initFlutter();
    await Hive.openBox<String>(_boxName);
  }

  Box<String> get _box => Hive.box<String>(_boxName);

  Future<void> save(DashboardData data) =>
      _box.put(_key, jsonEncode(data.toJson()));

  /// null si rien n'a encore été mis en cache
  DashboardData? load() {
    final raw = _box.get(_key);
    if (raw == null) return null;
    try {
      return DashboardData.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
        fromCache: true,
      );
    } catch (_) {
      return null; // cache corrompu : on l'ignore
    }
  }

  Future<void> clear() => _box.delete(_key);
}