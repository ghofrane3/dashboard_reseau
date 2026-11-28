enum ServerStatus { ok, warning, down }

class ServerInfo {
  final String name;
  final ServerStatus status;
  final int cpu; // %
  final int ram; // %

  const ServerInfo({
    required this.name,
    required this.status,
    required this.cpu,
    required this.ram,
  });

  factory ServerInfo.fromJson(Map<String, dynamic> json) => ServerInfo(
        name: json['name'] as String,
        status: ServerStatus.values.byName(json['status'] as String),
        cpu: (json['cpu'] as num).toInt(),
        ram: (json['ram'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'status': status.name,
        'cpu': cpu,
        'ram': ram,
      };
}

/// Tout ce qu'affiche le dashboard, reçu de l'API (ou lu depuis le cache)
class DashboardData {
  final List<ServerInfo> servers;
  final List<double> cpuHistory;
  final List<double> ramHistory;
  final List<String> alerts;
  final DateTime fetchedAt;

  /// true = données lues depuis le stockage local (mode hors ligne)
  final bool fromCache;

  const DashboardData({
    required this.servers,
    required this.cpuHistory,
    required this.ramHistory,
    required this.alerts,
    required this.fetchedAt,
    this.fromCache = false,
  });

  factory DashboardData.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = false,
  }) {
    List<double> doubles(String key) =>
        (json[key] as List).map((e) => (e as num).toDouble()).toList();

    return DashboardData(
      servers: (json['servers'] as List)
          .map((e) => ServerInfo.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      cpuHistory: doubles('cpuHistory'),
      ramHistory: doubles('ramHistory'),
      alerts: (json['alerts'] as List).map((e) => e as String).toList(),
      fetchedAt: json['fetchedAt'] != null
          ? DateTime.parse(json['fetchedAt'] as String)
          : DateTime.now(),
      fromCache: fromCache,
    );
  }

  Map<String, dynamic> toJson() => {
        'servers': servers.map((s) => s.toJson()).toList(),
        'cpuHistory': cpuHistory,
        'ramHistory': ramHistory,
        'alerts': alerts,
        'fetchedAt': fetchedAt.toIso8601String(),
      };
}

/// 14:05:09
String formatTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}