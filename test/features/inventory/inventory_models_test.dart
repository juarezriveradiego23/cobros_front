import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';

import '../../helpers/fake_inventory_api.dart';

/// `INSTANT_PATTERN` de la API (design §9.3.2).
final _instant = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,3})?)?(Z|[+-]\d{2}:\d{2})$',
);

void main() {
  group('dayRangeToQuery', () {
    test('inicio a medianoche local y fin a las 23:59:59.999 local, en UTC '
        'con 3 decimales y Z', () {
      final range = dayRangeToQuery(
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 3),
      );
      expect(range.from, matches(_instant));
      expect(range.to, matches(_instant));
      expect(range.from, endsWith('.000Z'));
      expect(range.to, endsWith('.999Z'));
      expect(DateTime.parse(range.from).toLocal(), DateTime(2026, 12, 1));
      expect(
        DateTime.parse(range.to).toLocal(),
        DateTime(2026, 12, 3, 23, 59, 59, 999),
      );
      expect(range.from, DateTime(2026, 12, 1).toUtc().toIso8601String());
    });

    test('ignora la hora de los días recibidos', () {
      final range = dayRangeToQuery(
        DateTime(2026, 12, 1, 15, 30),
        DateTime(2026, 12, 1, 8),
      );
      expect(DateTime.parse(range.from).toLocal(), DateTime(2026, 12, 1));
      expect(
        DateTime.parse(range.to).toLocal(),
        DateTime(2026, 12, 1, 23, 59, 59, 999),
      );
    });
  });

  group('StockRow.fromJson', () {
    Map<String, dynamic> row({bool costs = true}) => {
      'inventoryId': 'i-1',
      'warehouse': {
        'id': 'w-1',
        'code': 'principal',
        'name': 'Principal',
        'isActive': true,
      },
      'variant': {
        'id': 'v-1',
        'name': '1 kg',
        'sku': 'DEMOB-SEM-1K',
        'isActive': true,
      },
      'product': {'id': 'p-1', 'name': 'Semilla', 'isActive': true},
      'unit': {'symbol': 'kg', 'precision': 3},
      'onHand': '12.500',
      'reserved': '0.000',
      'available': '12.500',
      'minimum': null,
      'belowMinimum': false,
      'updatedAt': '2026-12-01T10:00:00.000Z',
      if (costs) 'averageCost': '28.3000',
      if (costs) 'stockValue': '353.75',
    };

    test('cantidades y costos como Decimal', () {
      final r = StockRow.fromJson(row());
      expect(r.onHand, Decimal.parse('12.5'));
      expect(r.averageCost, Decimal.parse('28.3'));
      expect(r.stockValue, Decimal.parse('353.75'));
      expect(r.minimum, isNull);
      expect(r.unit.format(r.onHand), '12.500 kg');
    });

    test('sin claves de costo quedan en null', () {
      final r = StockRow.fromJson(row(costs: false));
      expect(r.averageCost, isNull);
      expect(r.stockValue, isNull);
    });
  });

  test('MovementType lee los tipos de la API y tiene etiqueta', () {
    for (final type in MovementType.values) {
      expect(MovementType.fromApi(type.apiValue), type);
      expect(type.label, isNotEmpty);
    }
    expect(MovementType.fromApi('adjustment_in').label, 'Ajuste de entrada');
  });

  test('DocumentRef.path de transfer, sale y adjustment', () {
    DocumentRef ref(String type) =>
        DocumentRef(type: type, id: 'x-1', folio: 'F-1');
    expect(ref('transfer').path, '/inventory/transfers/x-1');
    expect(ref('sale').path, '/sales/x-1');
    expect(ref('adjustment').path, '/inventory/adjustments/x-1');
  });

  test('DocumentRef de una recepción de compra: ruta de su orden y texto '
      '"RC-… (OC-…)"', () {
    final ref = DocumentRef.fromJson({
      'type': 'purchase_receipt',
      'id': 'gr-1',
      'folio': 'RC-MATRIZ-000001',
      'purchaseOrder': {'id': 'po-1', 'folio': 'OC-MATRIZ-000001'},
    });
    expect(ref.purchaseOrderId, 'po-1');
    expect(ref.purchaseOrderFolio, 'OC-MATRIZ-000001');
    expect(ref.path, '/purchases/po-1');
    expect(ref.label, 'RC-MATRIZ-000001 (OC-MATRIZ-000001)');
    final adjustment = DocumentRef.fromJson({
      'type': 'adjustment',
      'id': 'adj-1',
      'folio': 'AJ-000001',
    });
    expect(adjustment.purchaseOrderId, isNull);
    expect(adjustment.label, 'AJ-000001');
    expect(
      MovementType.fromApi('purchase_receipt').label,
      'Recepción de compra',
    );
  });

  test('VariantOption.taxProfile: el de la API o null si no viene', () {
    final base = {
      'variant': {'id': 'v-1', 'name': 'Única', 'sku': 'S', 'isActive': true},
      'product': {'id': 'p-1', 'name': 'P', 'isActive': true},
      'unit': {'symbol': 'pza', 'precision': 0},
      'primaryBarcode': null,
      'onHand': '1',
      'reserved': '0',
      'available': '1',
    };
    expect(VariantOption.fromJson(base).taxProfile, isNull);
    expect(
      VariantOption.fromJson({...base, 'taxProfile': 'IVA_8'}).taxProfile,
      TaxProfile.iva8,
    );
  });

  test('kardex de ventas: "Venta" y "Cancelación de venta"', () {
    expect(MovementType.fromApi('sale').label, 'Venta');
    expect(
      MovementType.fromApi('sale_cancellation'),
      MovementType.saleCancellation,
    );
    expect(MovementType.saleCancellation.label, 'Cancelación de venta');
  });

  test('isNegative viene de la API o, sin ella, de onHand < 0', () {
    StockEntry entry(String onHand, [bool? isNegative]) => StockEntry.fromJson({
      ...stockEntryJson(onHand: onHand),
      'isNegative': ?isNegative,
    });
    expect(entry('-1.500', true).isNegative, isTrue);
    expect(entry('0', false).isNegative, isFalse);
    expect(entry('-2').isNegative, isTrue);
    expect(entry('2').isNegative, isFalse);
  });

  group('costo de lo vendido sin existencia', () {
    test('costPendingQuantity en el saldo; sin la clave queda en null', () {
      final pending = StockRow.fromJson({
        ...stockRowJson(),
        'costPendingQuantity': '2.500',
      });
      expect(pending.costPendingQuantity, Decimal.parse('2.5'));
      expect(pending.hasCostPending, isTrue);
      final none = StockEntry.fromJson({
        ...stockEntryJson(),
        'costPendingQuantity': '0',
      });
      expect(none.hasCostPending, isFalse);
      final absent = StockEntry.fromJson(stockEntryJson());
      expect(absent.costPendingQuantity, isNull);
      expect(absent.hasCostPending, isFalse);
    });

    test('kardex con costos: costResolution con fuentes y resolves en la '
        'entrada', () {
      final sale = KardexEntry.fromJson({
        ...kardexEntryJson(
          type: 'sale',
          direction: 'outbound',
          quantity: '-5',
          document: {'type': 'sale', 'id': 's-1', 'folio': 'MATRIZ-000002'},
        ),
        'unitCost': null,
        'costPendingQuantity': '0',
        'costResolution': {
          'status': 'resolved',
          'resolvedQuantity': '5',
          'pendingQuantity': '0',
          'unitCost': '11.2000',
          'sources': [
            {
              'movementId': 'm-3',
              'sequence': 3,
              'type': 'adjustment_in',
              'document': {
                'type': 'adjustment',
                'id': 'a-3',
                'folio': 'AJ-000003',
              },
              'quantity': '2',
              'unitCost': '10.0000',
              'amount': '20.00',
            },
          ],
        },
      });
      final resolution = sale.costResolution!;
      expect(resolution.status, CostResolutionStatus.resolved);
      expect(resolution.unitCost, Decimal.parse('11.2'));
      expect(resolution.sources.single.document?.folio, 'AJ-000003');
      expect(resolution.sources.single.amount, Decimal.parse('20'));
      expect(sale.costPendingQuantity, Decimal.zero);
      expect(sale.resolves, isEmpty);

      final inbound = KardexEntry.fromJson({
        ...kardexEntryJson(costs: true),
        'costPendingQuantity': null,
        'costResolution': null,
        'resolves': [
          {
            'movementId': 'm-1',
            'sequence': 1,
            'type': 'sale',
            'document': {'type': 'sale', 'id': 's-1', 'folio': 'MATRIZ-000002'},
            'quantity': '2',
            'unitCost': '12.0000',
            'amount': '24.00',
          },
        ],
      });
      expect(inbound.costResolution, isNull);
      expect(inbound.costPendingQuantity, isNull);
      expect(inbound.resolves.single.type, MovementType.sale);
    });

    test('kardex sin costos: solo costPendingQuantity', () {
      final entry = KardexEntry.fromJson({
        ...kardexEntryJson(type: 'sale', direction: 'outbound'),
        'costPendingQuantity': '3',
      });
      expect(entry.costPendingQuantity, Decimal.parse('3'));
      expect(entry.costResolution, isNull);
      expect(entry.resolves, isEmpty);
    });
  });
}
