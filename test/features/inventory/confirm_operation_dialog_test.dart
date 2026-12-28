import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/inventory/domain/adjustment_models.dart';
import 'package:cobros_front/features/inventory/domain/operation_result.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';

import '../../helpers/fake_inventory_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _apply = '/api/v1/inventory/adjustments/adj-1/apply';

final _confirm = find.byKey(const Key('operation-confirm'));

typedef _Outcome = OperationOutcome<OperationResult<AdjustmentDetail>>;

Future<List<_Outcome>> _pump(
  WidgetTester tester,
  FakeInventoryBackend backend,
) async {
  final outcomes = <_Outcome>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: backend.overrides,
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => FilledButton(
              key: const Key('open'),
              onPressed: () async {
                final api = ref.read(adjustmentsApiProvider);
                outcomes.add(
                  await ConfirmOperationDialog.show(
                    context,
                    title: 'Aplicar AJ-000001',
                    summary: const Text('1 partida'),
                    confirmLabel: 'Aplicar',
                    run: (key) => api.apply('adj-1', idempotencyKey: key),
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  return outcomes;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

List<String?> _keys(FakeInventoryBackend backend) => [
  for (final r in backend.adapter.requests)
    if (r.uri.path == _apply) r.headers['Idempotency-Key'] as String?,
];

FakeResponse _ok() =>
    FakeResponse(200, operationJson(adjustmentJson(status: 'applied')));

void main() {
  testWidgets('un error de red deja "Reintentar" con la misma clave; al '
      'reabrir se usa otra', (tester) async {
    final backend = FakeInventoryBackend();
    var calls = 0;
    backend.adapter.on('POST', _apply, (_) {
      calls++;
      return calls == 1 ? const FakeResponse.networkError() : _ok();
    });
    final outcomes = await _pump(tester, backend);

    await _tap(tester, find.byKey(const Key('open')));
    expect(find.text('Aplicar AJ-000001'), findsOneWidget);
    await _tap(tester, _confirm);
    expect(find.text('No se pudo conectar con el servidor'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(outcomes, isEmpty);

    await _tap(tester, _confirm);
    expect(find.text('Aplicar AJ-000001'), findsNothing);
    expect(outcomes.single, isA<OperationSucceeded<Object?>>());
    expect(_keys(backend), ['key-1', 'key-1']);

    await _tap(tester, find.byKey(const Key('open')));
    await _tap(tester, _confirm);
    expect(_keys(backend), ['key-1', 'key-1', 'key-2']);
    expect(outcomes, hasLength(2));
  });

  testWidgets('concurrent_update también se reintenta con la misma clave', (
    tester,
  ) async {
    final backend = FakeInventoryBackend();
    var calls = 0;
    backend.adapter.on('POST', _apply, (_) {
      calls++;
      return calls == 1
          ? FakeResponse(
              409,
              errorJson(
                409,
                'concurrent_update',
                'Otra operación modificó las existencias al mismo tiempo; '
                    'vuelve a intentarlo',
              ),
            )
          : _ok();
    });
    final outcomes = await _pump(tester, backend);
    await _tap(tester, find.byKey(const Key('open')));
    await _tap(tester, _confirm);
    expect(
      find.text(
        'Otra operación modificó las existencias al mismo tiempo; vuelve a '
        'intentarlo.',
      ),
      findsOneWidget,
    );
    await _tap(tester, _confirm);
    expect(outcomes.single, isA<OperationSucceeded<Object?>>());
    expect(_keys(backend), ['key-1', 'key-1']);
  });

  testWidgets('un 409 de negocio cierra con failed y la partida', (
    tester,
  ) async {
    const message =
        'Partida 2 (REF-600): no hay existencia suficiente; disponible 1';
    final backend = FakeInventoryBackend();
    backend.adapter.on(
      'POST',
      _apply,
      (_) => FakeResponse(
        409,
        errorJson(
          409,
          'insufficient_stock',
          message,
          extra: {'line': 2, 'sku': 'REF-600', 'available': '1'},
        ),
      ),
    );
    final outcomes = await _pump(tester, backend);
    await _tap(tester, find.byKey(const Key('open')));
    await _tap(tester, _confirm);
    expect(find.text('Aplicar AJ-000001'), findsNothing);
    final failed = outcomes.single as OperationFailed<Object?>;
    expect(failed.failure.line, 2);
    expect(failed.failure.message, message);
    expect(failed.failure.code, 'insufficient_stock');
  });

  testWidgets('Cancelar cierra sin petición', (tester) async {
    final backend = FakeInventoryBackend();
    backend.adapter.on('POST', _apply, (_) => _ok());
    final outcomes = await _pump(tester, backend);
    await _tap(tester, find.byKey(const Key('open')));
    await _tap(tester, find.byKey(const Key('operation-cancel')));
    expect(outcomes.single, isA<OperationCancelled<Object?>>());
    expect(backend.adapter.count('POST', _apply), 0);
    // La clave tomada al abrir se descarta: la siguiente apertura usa otra.
    await _tap(tester, find.byKey(const Key('open')));
    await _tap(tester, _confirm);
    expect(_keys(backend), ['key-2']);
  });
}
