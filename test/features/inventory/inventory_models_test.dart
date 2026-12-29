import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
