import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'auth_state.dart';
import 'dashboard_repository.dart';
import 'server_model.dart';

const kAccent = Color(0xFFC6F135);
const kCard = Color(0xFF141414);

/// Page : interroge l'API toutes les 5 secondes
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      ref.read(dashboardProvider.notifier).refresh();
    });
    // Données fraîches dès l'arrivée (ignoré si le 1er chargement est en cours)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(dashboardProvider.notifier).refresh();
    });
  }

  @override
  void dispose() {
    _timer?.cancel(); // plus de requêtes quand on quitte la page
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(dashboardProvider);
    final offlineSim = ref.watch(offlineSimProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Network Dashboard'),
        backgroundColor: Colors.black,
        actions: [
          IconButton(
            icon: Icon(offlineSim ? Icons.wifi_off : Icons.wifi),
            color: offlineSim ? Colors.orangeAccent : null,
            tooltip:
                offlineSim ? 'Rétablir le réseau' : 'Simuler une coupure réseau',
            onPressed: () {
              ref.read(offlineSimProvider.notifier).toggle();
              ref.read(dashboardProvider.notifier).refresh();
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Rafraîchir',
            onPressed: () => ref.read(dashboardProvider.notifier).refresh(),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Déconnexion',
            onPressed: () => ref.read(authProvider.notifier).logout(),
          ),
        ],
      ),
      body: dashboard.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Colors.white54),
              const SizedBox(height: 12),
              const Text('Impossible de charger les données'),
              const Text('Aucune donnée locale disponible.',
                  style: TextStyle(color: Colors.white54)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => ref.invalidate(dashboardProvider),
                child: const Text('Réessayer'),
              ),
            ],
          ),
        ),
        data: (data) => DashboardBody(data: data),
      ),
    );
  }
}

/// Mise en page responsive (atelier 1) alimentée par les données de l'API
class DashboardBody extends StatelessWidget {
  final DashboardData data;
  const DashboardBody({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final isWide = w >= 900; // tablette / desktop
        final isMedium = w >= 600 && w < 900; // petite tablette
        // sinon : smartphone

        final grid = ServerGrid(
          servers: data.servers,
          columns: isWide || isMedium ? 2 : 1,
        );
        final chart = ChartCard(cpu: data.cpuHistory, ram: data.ramHistory);
        final alertsCard = AlertsCard(alerts: data.alerts);
        const logsCard = LogsCard();
        const vGap = SizedBox(height: 16);
        const hGap = SizedBox(width: 16);

        final Widget content;
        if (isWide) {
          content = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: grid),
              hGap,
              Expanded(
                flex: 2,
                child: Column(
                  children: [chart, vGap, alertsCard, vGap, logsCard],
                ),
              ),
            ],
          );
        } else if (isMedium) {
          content = Column(
            children: [
              grid,
              vGap,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: chart),
                  hGap,
                  Expanded(
                    child: Column(children: [alertsCard, vGap, logsCard]),
                  ),
                ],
              ),
            ],
          );
        } else {
          content = Column(
            children: [grid, vGap, chart, vGap, alertsCard, vGap, logsCard],
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              StatusBanner(data: data),
              vGap,
              content,
            ],
          ),
        );
      },
    );
  }
}

/// Atelier 3 : dit clairement si on affiche des données en ligne ou locales
class StatusBanner extends StatelessWidget {
  final DashboardData data;
  const StatusBanner({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final offline = data.fromCache;
    final color = offline ? Colors.orangeAccent : Colors.greenAccent;
    final time = formatTime(data.fetchedAt);
    final text = offline
        ? 'Hors ligne : données locales du $time'
        : 'En ligne : mis à jour à $time';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(offline ? Icons.cloud_off : Icons.cloud_done,
              size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: color))),
        ],
      ),
    );
  }
}

/// Grille de cartes serveurs (nombre de colonnes variable)
class ServerGrid extends StatelessWidget {
  final List<ServerInfo> servers;
  final int columns;
  const ServerGrid({super.key, required this.servers, required this.columns});

  @override
  Widget build(BuildContext context) {
    const spacing = 16.0;
    return LayoutBuilder(
      builder: (context, c) {
        final itemWidth = (c.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final s in servers)
              SizedBox(width: itemWidth, child: ServerCard(server: s)),
          ],
        );
      },
    );
  }
}

/// Composant réutilisable : une carte serveur
class ServerCard extends StatelessWidget {
  final ServerInfo server;
  const ServerCard({super.key, required this.server});

  Color get _color => switch (server.status) {
        ServerStatus.ok => Colors.greenAccent,
        ServerStatus.warning => Colors.orangeAccent,
        ServerStatus.down => Colors.redAccent,
      };

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.circle, size: 12, color: _color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  server.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                server.status.name.toUpperCase(),
                style: TextStyle(color: _color, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 16),
          MetricBar(label: 'CPU', value: server.cpu),
          const SizedBox(height: 12),
          MetricBar(label: 'RAM', value: server.ram),
        ],
      ),
    );
  }
}

/// Indicateur réutilisable : label + pourcentage + barre animée
class MetricBar extends StatelessWidget {
  final String label;
  final int value;
  const MetricBar({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final color = value > 80 ? Colors.redAccent : kAccent;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(color: Colors.white70)),
            Text('$value%'),
          ],
        ),
        const SizedBox(height: 4),
        // La barre glisse vers la nouvelle valeur à chaque rafraîchissement
        TweenAnimationBuilder<double>(
          tween: Tween<double>(end: value / 100),
          duration: const Duration(milliseconds: 500),
          builder: (context, v, _) => ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: v,
              minHeight: 8,
              color: color,
              backgroundColor: Colors.white12,
            ),
          ),
        ),
      ],
    );
  }
}

/// Carte du graphe CPU / RAM
class ChartCard extends StatelessWidget {
  final List<double> cpu;
  final List<double> ram;
  const ChartCard({super.key, required this.cpu, required this.ram});

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('CPU / RAM',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(
            children: const [
              Icon(Icons.circle, size: 10, color: kAccent),
              SizedBox(width: 4),
              Text('CPU  '),
              Icon(Icons.circle, size: 10, color: Colors.lightBlueAccent),
              SizedBox(width: 4),
              Text('RAM'),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 180,
            width: double.infinity,
            child: Stack(
              children: [
                CustomPaint(size: Size.infinite, painter: GridPainter()),
                CustomPaint(
                  size: Size.infinite,
                  painter: LinePainter(cpu, kAccent),
                ),
                CustomPaint(
                  size: Size.infinite,
                  painter: LinePainter(ram, Colors.lightBlueAccent),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Grille horizontale du graphe (0, 25, 50, 75, 100 %)
class GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant GridPainter old) => false;
}

/// Dessine une courbe à partir d'une liste de valeurs (0 à 100)
class LinePainter extends CustomPainter {
  final List<double> data;
  final Color color;
  LinePainter(this.data, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (data.length < 2) return; // évite la division par zéro

    final path = Path();
    for (var i = 0; i < data.length; i++) {
      final x = size.width * i / (data.length - 1);
      final y = size.height * (1 - data[i] / 100);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  // Les données changent à chaque rafraîchissement : il faut redessiner
  @override
  bool shouldRepaint(covariant LinePainter old) =>
      old.data != data || old.color != color;
}

/// Carte des alertes
class AlertsCard extends StatelessWidget {
  final List<String> alerts;
  const AlertsCard({super.key, required this.alerts});

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Alertes',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (alerts.isEmpty)
            const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.greenAccent, size: 20),
                SizedBox(width: 8),
                Text('Aucune alerte'),
              ],
            ),
          for (final a in alerts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: Colors.redAccent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(a)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Journal des requêtes et erreurs (rempli par l'intercepteur Dio)
class LogsCard extends ConsumerWidget {
  const LogsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(logProvider);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Journal réseau',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: logs.isEmpty
                ? const Text('Aucune requête',
                    style: TextStyle(color: Colors.white54))
                : ListView.builder(
                    itemCount: logs.length,
                    itemBuilder: (context, i) => Text(
                      logs[i],
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: logs[i].contains('✗')
                            ? Colors.redAccent
                            : Colors.white70,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Conteneur réutilisable (fond sombre + bordure arrondie)
class Panel extends StatelessWidget {
  final Widget child;
  const Panel({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: child,
    );
  }
}