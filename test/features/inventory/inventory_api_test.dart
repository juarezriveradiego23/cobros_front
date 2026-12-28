import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/inventory/data/adjustments_api.dart';
import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/data/transfers_api.dart';
import 'package:cobros_front/features/inventory/data/warehouses_api.dart';
import 'package:cobros_front/features/inventory/domain/adjustment_models.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/transfer_models.dart';

import '../../helpers/fake_inventory_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _adjustments = AdjustmentsApi.path;
const _transfers = TransfersApi.path;

void main() {
  late RoutingHttpAdapter adapter;
  late InventoryApi inventory;
  late AdjustmentsApi adjustments;
  late TransfersApi transfers;
  late WarehousesApi warehouses;

  setUp(() {
    adapter = RoutingHttpAdapter();
    final dio = createDio('http://api.test')..httpClientAdapter = adapter;
    inventory = InventoryApi(dio);
    adjustments = AdjustmentsApi(dio);
    transfers = TransfersApi(dio);
    warehouses = WarehousesApi(dio);
  });

  group('InventoryApi', () {
    test(
      'stock manda los filtros y lee cantidades y costos como Decimal',
      () async {
        adapter.on(
          'GET',
          stockPath,
          (_) => FakeResponse(
            200,
            pageJson([
              stockRowJson(
                unit: unitJsonOf(symbol: 'kg', precision: 3),
                onHand: '12.500',
                costs: true,
              ),
            ], total: 21),
          ),
        );
        final page = await inventory.stock(
          warehouseId: 'w-1',
          search: 'semilla',
          belowMinimum: true,
          nonZero: true,
          page: 2,
        );
        expect(adapter.last('GET', stockPath).uri.queryParameters, {
          'warehouseId': 'w-1',
          'search': 'semilla',
          'belowMinimum': 'true',
          'nonZero': 'true',
          'page': '2',
          'pageSize': '20',
        });
        final row = page.items.single;
        expect(row.onHand, isA<Decimal>());
        expect(row.onHand, Decimal.parse('12.5'));
        expect(row.averageCost, Decimal.parse('10.5714'));
        expect(row.stockValue, Decimal.parse('253.71'));
        expect(row.minimum, Decimal.parse('30'));
        expect(row.belowMinimum, isTrue);
        expect(page.total, 21);
      },
    );

    test(
      'stock sin filtros no manda claves vacías y sin costos da null',
      () async {
        adapter.on(
          'GET',
          stockPath,
          (_) => FakeResponse(200, pageJson([stockRowJson()])),
        );
        final page = await inventory.stock(search: '');
        expect(adapter.last('GET', stockPath).uri.queryParameters, {
          'page': '1',
          'pageSize': '20',
        });
        expect(page.items.single.averageCost, isNull);
        expect(page.items.single.stockValue, isNull);
      },
    );

    test('variantOptions busca en el almacén', () async {
      adapter.on(
        'GET',
        variantOptionsPath('w-1'),
        (_) => FakeResponse(200, pageJson([variantOptionJson(onHand: '0')])),
      );
      final page = await inventory.variantOptions('w-1', search: '7501');
      expect(
        adapter.last('GET', variantOptionsPath('w-1')).uri.queryParameters,
        {'search': '7501', 'page': '1', 'pageSize': '20'},
      );
      expect(page.items.single.onHand, Decimal.zero);
      expect(page.items.single.primaryBarcode, '7501055363063');
    });

    test('kardex manda from, to, types y order', () async {
      final path = kardexPath('v-1', 'w-1');
      adapter.on(
        'GET',
        path,
        (_) => FakeResponse(
          200,
          kardexPageJson(
            items: [
              kardexEntryJson(
                type: 'adjustment_out',
                direction: 'outbound',
                quantity: '-2',
              ),
            ],
          ),
        ),
      );
      final range = dayRangeToQuery(
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 3),
      );
      final page = await inventory.kardex(
        'v-1',
        'w-1',
        from: range.from,
        to: range.to,
        types: [MovementType.adjustmentIn, MovementType.adjustmentOut],
        descending: true,
      );
      expect(adapter.last('GET', path).uri.queryParameters, {
        'from': range.from,
        'to': range.to,
        'types': 'adjustment_in,adjustment_out',
        'order': 'desc',
        'page': '1',
        'pageSize': '20',
      });
      final entry = page.items.single;
      expect(entry.quantity, Decimal.parse('-2'));
      expect(entry.direction, StockDirection.outbound);
      expect(entry.document!.folio, 'AJ-000001');
      expect(entry.unitCost, isNull);
      expect(page.balance.onHand, Decimal.parse('24'));
    });

    test('setMinimum manda la cantidad con la precisión o null', () async {
      final path = minimumPath('v-1', 'w-1');
      adapter.on('PUT', path, (_) => FakeResponse(200, stockEntryJson()));
      await inventory.setMinimum('v-1', 'w-1', Decimal.parse('2.5'), 3);
      expect(adapter.last('PUT', path).data, {'minimumQuantity': '2.500'});
      await inventory.setMinimum('v-1', 'w-1', null, 3);
      expect(adapter.last('PUT', path).data, {'minimumQuantity': null});
    });

    test('el invalid_quantity_precision del mínimo no trae line', () async {
      const message = 'REF-600: la unidad pza admite hasta 0 decimales';
      adapter.on(
        'PUT',
        minimumPath('v-1', 'w-1'),
        (_) => FakeResponse(
          400,
          errorJson(
            400,
            'invalid_quantity_precision',
            message,
            extra: {'sku': 'REF-600'},
          ),
        ),
      );
      try {
        await inventory.setMinimum('v-1', 'w-1', Decimal.parse('1'), 0);
        fail('debió fallar');
      } on ApiError catch (e) {
        expect(e.details, {'sku': 'REF-600'});
        final failure = InventoryFailure.from(e);
        expect(failure.line, isNull);
        expect(failure.message, message);
        expect(failure.retryable, isFalse);
      }
    });
  });

  group('AdjustmentsApi', () {
    test('list manda los filtros', () async {
      adapter.on(
        'GET',
        _adjustments,
        (_) => FakeResponse(200, pageJson([adjustmentJson()])),
      );
      final page = await adjustments.list(
        warehouseId: 'w-1',
        status: AdjustmentStatus.draft,
        reason: AdjustmentReason.physicalCount,
      );
      expect(adapter.last('GET', _adjustments).uri.queryParameters, {
        'warehouseId': 'w-1',
        'status': 'draft',
        'reason': 'physical_count',
        'page': '1',
        'pageSize': '20',
      });
      expect(page.items.single.reason, AdjustmentReason.correction);
    });

    test('create manda las partidas con la precisión de la unidad', () async {
      adapter.on(
        'POST',
        _adjustments,
        (_) => FakeResponse(201, adjustmentJson()),
      );
      await adjustments.create(
        AdjustmentDraft(
          warehouseId: 'w-1',
          reason: AdjustmentReason.correction,
          notes: '  ',
          items: [
            AdjustmentDraftItem(
              variantId: 'v-1',
              precision: 3,
              quantity: Decimal.parse('1.25'),
              direction: StockDirection.inbound,
              unitCost: Decimal.parse('72'),
            ),
          ],
        ),
      );
      expect(adapter.last('POST', _adjustments).data, {
        'warehouseId': 'w-1',
        'reason': 'correction',
        'items': [
          {
            'variantId': 'v-1',
            'quantity': '1.250',
            'direction': 'inbound',
            'unitCost': '72.0000',
          },
        ],
      });
    });

    test('apply manda Idempotency-Key con 30 s de espera', () async {
      adapter.on(
        'POST',
        '$_adjustments/adj-1/apply',
        (_) => FakeResponse(
          200,
          operationJson(
            adjustmentJson(status: 'applied'),
            movements: [
              {
                'id': 'm-1',
                'variantId': 'v-1',
                'warehouseId': 'w-1',
                'sequence': 2,
                'type': 'adjustment_in',
                'quantity': '1',
                'onHandAfter': '25',
                'line': 1,
              },
            ],
            balances: [
              {'variantId': 'v-1', 'warehouseId': 'w-1', 'onHand': '25'},
            ],
          ),
        ),
      );
      final result = await adjustments.apply('adj-1', idempotencyKey: 'k-1');
      final request = adapter.last('POST', '$_adjustments/adj-1/apply');
      expect(request.headers['Idempotency-Key'], 'k-1');
      expect(request.receiveTimeout, const Duration(seconds: 30));
      expect(result.document.status, AdjustmentStatus.applied);
      expect(result.movements.single.onHandAfter, Decimal.parse('25'));
      expect(result.balances.single.averageCost, isNull);
    });

    test('un 409 con partida conserva line y el mensaje de la API', () async {
      const message =
          'Partida 2 (REF-600): no hay existencia suficiente; disponible 1';
      adapter.on(
        'POST',
        '$_adjustments/adj-1/apply',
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
      try {
        await adjustments.apply('adj-1', idempotencyKey: 'k-1');
        fail('debió fallar');
      } on ApiError catch (e) {
        expect(e.details['line'], 2);
        expect(e.details['available'], '1');
        final failure = InventoryFailure.from(e);
        expect(failure.line, 2);
        expect(failure.message, message);
        expect(failure.code, 'insufficient_stock');
      }
    });

    test(
      'invalid_quantity_precision de una partida usa el mensaje de la API',
      () async {
        const message =
            'Partida 1 (REF-600): la unidad pza admite hasta 0 decimales';
        adapter.on(
          'POST',
          '$_adjustments/adj-1/apply',
          (_) => FakeResponse(
            400,
            errorJson(
              400,
              'invalid_quantity_precision',
              message,
              extra: {'line': 1, 'sku': 'REF-600'},
            ),
          ),
        );
        final failure = await adjustments
            .apply('adj-1', idempotencyKey: 'k')
            .then<InventoryFailure?>(
              (_) => null,
              onError: InventoryFailure.from,
            );
        expect(failure!.line, 1);
        expect(failure.message, message);
      },
    );

    test('concurrent_update y errores de red son reintentables', () async {
      adapter.on(
        'POST',
        '$_adjustments/adj-1/apply',
        (_) => FakeResponse(
          409,
          errorJson(
            409,
            'concurrent_update',
            'Otra operación modificó las existencias al mismo tiempo; vuelve '
                'a intentarlo',
          ),
        ),
      );
      final conflict = await adjustments
          .apply('adj-1', idempotencyKey: 'k')
          .then<InventoryFailure?>((_) => null, onError: InventoryFailure.from);
      expect(conflict!.retryable, isTrue);
      // El mensaje de la API, con punto final; nunca el del catálogo.
      expect(
        conflict.message,
        'Otra operación modificó las existencias al mismo tiempo; vuelve a '
        'intentarlo.',
      );
      adapter.on(
        'POST',
        '$_adjustments/adj-1/apply',
        (_) => FakeResponse(409, {
          'statusCode': 409,
          'errorCode': 'concurrent_update',
        }),
      );
      final bare = await adjustments
          .apply('adj-1', idempotencyKey: 'k')
          .then<InventoryFailure?>((_) => null, onError: InventoryFailure.from);
      expect(bare!.message, InventoryFailure.concurrentUpdateMessage);
      expect(
        InventoryFailure.concurrentUpdateMessage,
        'Otro usuario modificó este registro al mismo tiempo; vuelve a '
        'intentarlo.',
      );
      adapter.on(
        'POST',
        '$_adjustments/adj-1/apply',
        (_) => const FakeResponse.networkError(),
      );
      final network = await adjustments
          .apply('adj-1', idempotencyKey: 'k')
          .then<InventoryFailure?>((_) => null, onError: InventoryFailure.from);
      expect(network!.retryable, isTrue);
    });
  });

  group('TransfersApi', () {
    test('send manda Idempotency-Key', () async {
      adapter.on(
        'POST',
        '$_transfers/tr-1/send',
        (_) => FakeResponse(200, operationJson(transferJson())),
      );
      final result = await transfers.send('tr-1', idempotencyKey: 'k-2');
      final request = adapter.last('POST', '$_transfers/tr-1/send');
      expect(request.headers['Idempotency-Key'], 'k-2');
      expect(request.receiveTimeout, const Duration(seconds: 30));
      expect(result.document.status, TransferStatus.sent);
    });

    test('receive manda las partidas recibidas y la clave', () async {
      adapter.on(
        'POST',
        '$_transfers/tr-1/receive',
        (_) => FakeResponse(
          200,
          operationJson(
            transferJson(
              status: 'received',
              items: [
                transferItemJson(receivedQuantity: '4', shortageQuantity: '1'),
              ],
            ),
          ),
        ),
      );
      final result = await transfers.receive('tr-1', [
        ReceiveLine(
          itemId: 'ti-1',
          receivedQuantity: Decimal.parse('4'),
          precision: 0,
        ),
        ReceiveLine(
          itemId: 'ti-2',
          receivedQuantity: Decimal.parse('0.5'),
          precision: 3,
        ),
      ], idempotencyKey: 'k-3');
      final request = adapter.last('POST', '$_transfers/tr-1/receive');
      expect(request.headers['Idempotency-Key'], 'k-3');
      expect(request.data, {
        'items': [
          {'itemId': 'ti-1', 'receivedQuantity': '4'},
          {'itemId': 'ti-2', 'receivedQuantity': '0.500'},
        ],
      });
      expect(result.document.items.single.shortageQuantity, Decimal.one);
      expect(result.document.shortageValueTotal, isNull);
    });

    test('list manda origen, destino y estado', () async {
      adapter.on(
        'GET',
        _transfers,
        (_) => FakeResponse(200, pageJson([transferJson()])),
      );
      await transfers.list(
        sourceWarehouseId: 'w-1',
        destinationWarehouseId: 'w-2',
        status: TransferStatus.sent,
      );
      expect(adapter.last('GET', _transfers).uri.queryParameters, {
        'sourceWarehouseId': 'w-1',
        'destinationWarehouseId': 'w-2',
        'status': 'sent',
        'page': '1',
        'pageSize': '20',
      });
    });
  });

  group('WarehousesApi', () {
    test('list manda status y update solo isDefault: true', () async {
      adapter
        ..on(
          'GET',
          WarehousesApi.path,
          (_) => FakeResponse(200, [warehouseInfoJson()]),
        )
        ..on(
          'PATCH',
          '${WarehousesApi.path}/w-1',
          (_) => FakeResponse(200, warehouseInfoJson()),
        );
      final list = await warehouses.list(status: CatalogStatus.all);
      expect(adapter.last('GET', WarehousesApi.path).uri.queryParameters, {
        'status': 'all',
      });
      expect(list.single.isDefault, isTrue);
      expect(list.single.branch.name, 'Matriz');
      await warehouses.update('w-1', name: 'Central');
      expect(adapter.last('PATCH', '${WarehousesApi.path}/w-1').data, {
        'name': 'Central',
      });
      await warehouses.update('w-1', makeDefault: true);
      expect(adapter.last('PATCH', '${WarehousesApi.path}/w-1').data, {
        'isDefault': true,
      });
    });
  });
}
