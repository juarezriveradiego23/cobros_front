import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/users/domain/user_models.dart';
import 'package:cobros_front/features/users/presentation/users_providers.dart';

/// Lista de usuarios con búsqueda, filtro de estado y "Cargar más".
class UsersListPage extends ConsumerStatefulWidget {
  const UsersListPage({super.key});

  @override
  ConsumerState<UsersListPage> createState() => _UsersListPageState();
}

class _UsersListPageState extends ConsumerState<UsersListPage> {
  static const int _pageSize = 20;

  final _search = TextEditingController();
  final List<UserSummary> _items = [];
  UserStatus? _status;
  int _page = 0;
  int _total = 0;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    _items.clear();
    _page = 0;
    _total = 0;
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(usersApiProvider)
          .list(
            status: _status,
            search: _search.text.trim(),
            page: _page + 1,
            pageSize: _pageSize,
          );
      if (!mounted) return;
      setState(() {
        _items.addAll(result.items);
        _page = result.page;
        _total = result.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final message = AuthFailure.from(e).message;
      setState(() {
        _loading = false;
        _error = message;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// Al volver del alta o del detalle, la lista se recarga.
  Future<void> _open(String path) async {
    await context.push<Object?>(path);
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canCreate = user?.can('users.create') ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Usuarios')),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: () => _open('/users/new'),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Nuevo usuario'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              key: const Key('users-search'),
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Buscar',
                hintText: 'Usuario, nombre, apellido o número de empleado',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: 'Buscar',
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: _reload,
                ),
              ),
              onSubmitted: (_) => _reload(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<UserStatus?>(
              segments: const [
                ButtonSegment(value: null, label: Text('Todos')),
                ButtonSegment(value: UserStatus.active, label: Text('Activos')),
                ButtonSegment(
                  value: UserStatus.inactive,
                  label: Text('Inactivos'),
                ),
              ],
              selected: {_status},
              onSelectionChanged: (selection) {
                setState(() => _status = selection.first);
                _reload();
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_items.isEmpty) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      if (_error != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _reload,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        );
      }
      return const Center(child: Text('No hay usuarios'));
    }
    final hasMore = _items.length < _total;
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: _items.length + (hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _items.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : OutlinedButton(
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final item = _items[index];
        return ListTile(
          title: Text(item.displayName),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  item.username,
                  if (item.roles.isNotEmpty)
                    item.roles.map((r) => r.name).join(', '),
                ].join(' · '),
              ),
              const SizedBox(height: 4),
              UserStatusChips(user: item),
            ],
          ),
          isThreeLine: true,
          onTap: () => _open('/users/${item.id}'),
        );
      },
    );
  }
}

/// Chips de estado: Activo/Inactivo, Bloqueado y Debe cambiar PIN.
class UserStatusChips extends StatelessWidget {
  const UserStatusChips({super.key, required this.user});

  final UserSummary user;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget chip(String label, Color color) => Chip(
      label: Text(label),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: color),
      labelStyle: TextStyle(color: color),
    );

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        user.isActive
            ? chip('Activo', colors.primary)
            : chip('Inactivo', colors.outline),
        if (user.isLocked) chip('Bloqueado', colors.error),
        if (user.mustChangePin) chip('Debe cambiar PIN', colors.tertiary),
      ],
    );
  }
}
