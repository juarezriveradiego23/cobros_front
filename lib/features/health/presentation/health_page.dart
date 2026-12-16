// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/app/config/app_config.dart';
import 'package:cobros_front/features/health/domain/health_status.dart';
import 'package:cobros_front/features/health/presentation/health_providers.dart';

/// Pantalla de diagnóstico: estado del backend y de la base local.
class HealthPage extends ConsumerWidget {
  const HealthPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(healthStatusProvider);
    final localDb = ref.watch(localDbCheckProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Estado del sistema')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.link),
            title: const Text('API'),
            subtitle: Text(AppConfig.apiBaseUrl),
          ),
          const Divider(),
          ...health.when(
            data: (status) => [
              _StatusTile(
                icon: Icons.cloud,
                label: 'Backend',
                value: _overallText(status.overall),
                good: status.isOk,
              ),
              _StatusTile(
                icon: Icons.storage,
                label: 'Base de datos (servidor)',
                value: status.database.name,
                good: status.database == ComponentStatus.up,
              ),
              _StatusTile(
                icon: Icons.memory,
                label: 'Redis',
                value: status.redis.name,
                good: status.redis == ComponentStatus.up,
              ),
              if (status.message != null)
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text(status.message!),
                ),
            ],
            loading: () => const [
              ListTile(
                leading: CircularProgressIndicator(),
                title: Text('Consultando backend...'),
              ),
            ],
            error: (error, _) => [
              _StatusTile(
                icon: Icons.cloud_off,
                label: 'Backend',
                value: 'error: $error',
                good: false,
              ),
            ],
          ),
          const Divider(),
          localDb.when(
            data: (count) => _StatusTile(
              icon: Icons.phone_android,
              label: 'Base de datos local',
              value: 'ok ($count registros)',
              good: true,
            ),
            loading: () => const ListTile(
              leading: CircularProgressIndicator(),
              title: Text('Abriendo base local...'),
            ),
            error: (error, _) => _StatusTile(
              icon: Icons.phone_android,
              label: 'Base de datos local',
              value: 'error: $error',
              good: false,
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          ref.invalidate(healthStatusProvider);
          ref.invalidate(localDbCheckProvider);
        },
        icon: const Icon(Icons.refresh),
        label: const Text('Actualizar'),
      ),
    );
  }

  static String _overallText(ApiOverall overall) => switch (overall) {
    ApiOverall.ok => 'ok',
    ApiOverall.error => 'error',
    ApiOverall.unreachable => 'sin conexión',
  };
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.good,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool good;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      trailing: Text(
        value,
        style: TextStyle(
          color: good ? colors.primary : colors.error,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
