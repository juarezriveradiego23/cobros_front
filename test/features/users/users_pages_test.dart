import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/auth/presentation/home_page.dart';
import 'package:cobros_front/features/users/domain/user_models.dart';
import 'package:cobros_front/features/users/presentation/user_detail_page.dart';
import 'package:cobros_front/features/users/presentation/user_form_page.dart';
import 'package:cobros_front/features/users/presentation/users_list_page.dart';
import 'package:cobros_front/features/users/presentation/users_providers.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_users_api.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  required Set<String> permissions,
  FakeUsersApi? api,
}) async {
  useTallSurface(tester);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentUserProvider.overrideWithValue(
          testUser(permissions: permissions),
        ),
        usersApiProvider.overrideWithValue(api ?? FakeUsersApi()),
      ],
      child: MaterialApp(home: page),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('lista', () {
    testWidgets('sin users.create no hay botón "Nuevo usuario"', (
      tester,
    ) async {
      await _pump(tester, const UsersListPage(), permissions: {'users.read'});

      expect(find.text('Luis Pérez'), findsOneWidget);
      expect(find.text('Nuevo usuario'), findsNothing);
    });

    testWidgets('con users.create aparece "Nuevo usuario"', (tester) async {
      await _pump(
        tester,
        const UsersListPage(),
        permissions: {'users.read', 'users.create'},
      );

      expect(find.text('Nuevo usuario'), findsOneWidget);
    });

    testWidgets('muestra chips de estado y carga más páginas', (tester) async {
      final api = FakeUsersApi(
        pageSize: 2,
        users: [
          sampleUser(id: 'a', username: 'a1', mustChangePin: true),
          sampleUser(
            id: 'b',
            username: 'b1',
            lockedUntil: DateTime.now().add(const Duration(minutes: 10)),
          ),
          sampleUser(id: 'c', username: 'c1', status: UserStatus.inactive),
        ],
      );
      await _pump(
        tester,
        const UsersListPage(),
        permissions: {'users.read'},
        api: api,
      );

      expect(find.text('Debe cambiar PIN'), findsOneWidget);
      expect(find.text('Bloqueado'), findsOneWidget);
      expect(find.text('Inactivo'), findsNothing);

      await tester.tap(find.text('Cargar más'));
      await tester.pumpAndSettle();

      expect(api.listedPages, [1, 2]);
      expect(find.text('Inactivo'), findsOneWidget);
      expect(find.text('Cargar más'), findsNothing);
    });
  });

  group('detalle', () {
    testWidgets('sin users.reset_pin no aparece "Restablecer PIN"', (
      tester,
    ) async {
      await _pump(
        tester,
        const UserDetailPage(userId: 'u-2'),
        permissions: {'users.read', 'users.update', 'users.deactivate'},
      );

      expect(find.text('caja1'), findsOneWidget);
      expect(find.text('Editar'), findsOneWidget);
      expect(find.text('Desactivar'), findsOneWidget);
      expect(find.text('Restablecer PIN'), findsNothing);
    });

    testWidgets('solo con users.read no hay acciones', (tester) async {
      await _pump(
        tester,
        const UserDetailPage(userId: 'u-2'),
        permissions: {'users.read'},
      );

      expect(find.text('Editar'), findsNothing);
      expect(find.text('Desactivar'), findsNothing);
      expect(find.text('Restablecer PIN'), findsNothing);
    });

    testWidgets('restablecer PIN valida el temporal y lo envía', (
      tester,
    ) async {
      final api = FakeUsersApi();
      await _pump(
        tester,
        const UserDetailPage(userId: 'u-2'),
        permissions: allUserPermissions,
        api: api,
      );

      await tester.tap(find.text('Restablecer PIN'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('reset-pin-field')),
        '111111',
      );
      await tester.tap(find.text('Restablecer'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'El PIN no puede ser seis dígitos iguales ni una secuencia '
          'consecutiva',
        ),
        findsOneWidget,
      );
      expect(api.resetPins, isEmpty);

      await tester.enterText(
        find.byKey(const Key('reset-pin-field')),
        '258046',
      );
      await tester.tap(find.text('Restablecer'));
      await tester.pumpAndSettle();

      expect(api.resetPins, [('u-2', '258046')]);
      expect(find.textContaining('PIN restablecido'), findsOneWidget);
    });

    testWidgets('desactivar pide confirmación y muestra errores de la API', (
      tester,
    ) async {
      final api = FakeUsersApi()
        ..actionError = const ApiError(
          statusCode: 409,
          errorCode: 'last_admin',
        );
      await _pump(
        tester,
        const UserDetailPage(userId: 'u-2'),
        permissions: allUserPermissions,
        api: api,
      );

      await tester.tap(find.text('Desactivar'));
      await tester.pumpAndSettle();
      expect(find.text('Desactivar usuario'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Desactivar'));
      await tester.pumpAndSettle();

      expect(find.text(AuthFailure.messages['last_admin']!), findsOneWidget);
    });
  });

  group('alta', () {
    testWidgets('valida y crea con sucursal, roles y PIN temporal', (
      tester,
    ) async {
      final api = FakeUsersApi();
      bool? result;
      await _pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await Navigator.of(context)
                .push<bool>(
                  MaterialPageRoute(builder: (_) => const UserFormPage()),
                ),
            child: const Text('abrir'),
          ),
        ),
        permissions: allUserPermissions,
        api: api,
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Crear usuario'));
      await tester.pumpAndSettle();
      expect(find.text('Elige al menos un rol'), findsOneWidget);
      expect(api.created, isEmpty);

      await tester.enterText(find.byKey(const Key('user-username')), 'Caja2');
      await tester.enterText(find.byKey(const Key('user-first-name')), 'Eva');
      await tester.enterText(find.byKey(const Key('user-last-name')), 'Ruiz');
      await tester.enterText(
        find.byKey(const Key('user-employee-number')),
        'CAJ-002',
      );
      await tester.tap(find.byKey(const Key('user-branch')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Matriz').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cajero'));
      await tester.enterText(
        find.byKey(const Key('user-temporary-pin')),
        '258046',
      );
      await tester.tap(find.text('Crear usuario'));
      await tester.pumpAndSettle();

      final created = api.created.single;
      expect(created.username, 'caja2');
      expect(created.branchId, 'b-1');
      expect(created.roleIds, ['r-cashier']);
      expect(created.temporaryPin, '258046');
      expect(result, isTrue);
    });
  });

  group('inicio', () {
    testWidgets('sin users.read no muestra "Usuarios"', (tester) async {
      await _pump(tester, const HomePage(), permissions: {});

      expect(find.text('Ana López'), findsOneWidget);
      expect(find.text('Usuarios'), findsNothing);
      expect(find.text('Estado del sistema'), findsOneWidget);
    });

    testWidgets('con users.read muestra "Usuarios"', (tester) async {
      await _pump(tester, const HomePage(), permissions: {'users.read'});

      expect(find.text('Usuarios'), findsOneWidget);
    });
  });
}
