import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/purchases/data/purchases_api.dart';
import 'package:cobros_front/features/purchases/domain/purchase_failure.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';

import '../../helpers/fake_inventory_api.dart' show errorJson;
import '../../helpers/fake_purchases_api.dart';
import '../../helpers/routing_http_adapter.dart';

Decimal _d(String value) => Decimal.parse(value);

const _draft = PurchaseDraft(
  supplierId: 'sup-1',
  warehouseId: 'w-1',
  notes: '  Entregar por la mañana ',
  expectedDate: '2027-01-15',
  items: [],
);

void main() {
  late FakePurchasesBackend backend;
  setUp(() => backend = FakePurchasesBackend());

  test('list manda los filtros (estados en orden, vencimiento con asOf y '
      'days) y lee la página', () async {
    final page = await backend.api.list(
      const PurchaseOrderFilter(
        statuses: {
          PurchaseOrderStatus.partiallyReceived,
          PurchaseOrderStatus.authorized,
        },
        supplierId: 'sup-1',
        warehouseId: 'w-1',
        from: '2026-12-01T06:00:00.000Z',
        to: '2026-12-31T05:59:59.999Z',
        folio: ' OC-MATRIZ ',
        origin: PurchaseOrderOrigin.direct,
        dueStatus: DueStatus.dueSoon,
        asOf: '2027-01-10',
        days: 7,
      ),
      page: 2,
    );
    expect(backend.adapter.last('GET', PurchasesApi.path).uri.queryParameters, {
      'status': 'authorized,partially_received',
      'supplierId': 'sup-1',
      'warehouseId': 'w-1',
      'from': '2026-12-01T06:00:00.000Z',
      'to': '2026-12-31T05:59:59.999Z',
      'folio': 'OC-MATRIZ',
      'origin': 'direct',
      'dueStatus': 'due_soon',
      'asOf': '2027-01-10',
      'days': '7',
      'page': '2',
      'pageSize': '20',
    });
    final row = page.items.single;
    expect(row.folio, 'OC-MATRIZ-000001');
    expect(row.status, PurchaseOrderStatus.draft);
    expect(row.status.label, 'Borrador');
    expect(row.supplier.displayName, 'Mayorista del Norte');
    expect(row.total, _d('1438.40'));
  });

  test('list sin filtros; vencidas no manda days', () async {
    await backend.api.list(const PurchaseOrderFilter());
    expect(backend.adapter.last('GET', PurchasesApi.path).uri.queryParameters, {
      'page': '1',
      'pageSize': '20',
    });
    await backend.api.list(
      const PurchaseOrderFilter(
        dueStatus: DueStatus.overdue,
        asOf: '2027-01-10',
        days: 7,
      ),
    );
    expect(backend.adapter.last('GET', PurchasesApi.path).uri.queryParameters, {
      'dueStatus': 'overdue',
      'asOf': '2027-01-10',
      'page': '1',
      'pageSize': '20',
    });
  });

  test('get lee el detalle completo con costos', () async {
    backend.adapter.on(
      'GET',
      purchaseOrderPath('po-1'),
      (_) => FakeResponse(
        200,
        purchaseOrderDetailJson(
          status: 'partially_received',
          items: [
            purchaseItemJson(
              receivedQuantity: '2',
              pendingQuantity: '2',
              discount: {'type': 'percent', 'value': '10.00'},
            ),
          ],
          receipts: [goodsReceiptJson()],
        ),
      ),
    );
    final d = await backend.api.get('po-1');
    expect(d.status, PurchaseOrderStatus.partiallyReceived);
    expect(d.version, 1);
    expect(d.header.tradeName, 'Ferretería Demo B');
    expect(d.supplier.phone, '8112345678');
    expect(d.supplier.contacts.single.name, 'Laura Méndez');
    expect(d.authorizedBy?.username, 'qa-gerente');
    final item = d.items.single;
    expect(item.description, 'Pinza de electricista');
    expect(item.unit.format(item.quantity), '4 pza');
    expect(item.pendingQuantity, _d('2'));
    expect(item.taxProfile, TaxProfile.iva16);
    expect(item.unitCost, _d('310'));
    expect(item.discount?.type, DiscountType.percent);
    expect(item.discount?.value, _d('10'));
    expect(item.netAmount, _d('1240'));
    expect(d.totals?.total, _d('1438.40'));
    expect(d.totals?.taxDetails.single.base, _d('1240'));
    expect(d.showsCosts, isTrue);
    final receipt = d.receipts.single;
    expect(receipt.folio, 'RC-MATRIZ-000001');
    expect(receipt.paymentTerms, PaymentTerms.credit);
    expect(receipt.dueDate, '2027-01-29');
    expect(receipt.totals?.total, _d('719.20'));
    expect(d.history.single.fromStatus, isNull);
    expect(d.history.single.status, PurchaseOrderStatus.draft);
  });

  test('sin inventory.read_costs los costos quedan en null', () async {
    backend.adapter.on(
      'GET',
      purchaseOrderPath('po-1'),
      (_) => FakeResponse(
        200,
        purchaseOrderDetailJson(
          status: 'partially_received',
          costs: false,
          receipts: [goodsReceiptJson(costs: false)],
        ),
      ),
    );
    final d = await backend.api.get('po-1');
    expect(d.total, isNull);
    expect(d.totals, isNull);
    expect(d.showsCosts, isFalse);
    final item = d.items.single;
    expect(item.quantity, _d('4'));
    for (final value in [
      item.unitCost,
      item.discount,
      item.grossAmount,
      item.discountAmount,
      item.netAmount,
      item.taxAmount,
      item.totalAmount,
      item.inventoryUnitCost,
    ]) {
      expect(value, isNull);
    }
    final receipt = d.receipts.single;
    expect(receipt.totals, isNull);
    expect(receipt.items.single.quantity, _d('2'));
    expect(receipt.items.single.unitCost, isNull);
    expect(receipt.items.single.netAmount, isNull);
  });

  test('create y update mandan el borrador con cantidades y costos de la '
      'API', () async {
    backend.adapter
      ..on(
        'POST',
        PurchasesApi.path,
        (_) => FakeResponse(201, purchaseOrderDetailJson()),
      )
      ..on(
        'PUT',
        purchaseOrderPath('po-1'),
        (_) => FakeResponse(200, purchaseOrderDetailJson(version: 2)),
      );
    final draft = PurchaseDraft(
      supplierId: _draft.supplierId,
      warehouseId: _draft.warehouseId,
      notes: _draft.notes,
      expectedDate: _draft.expectedDate,
      items: [
        PurchaseLineDraft(
          variantId: 'v-pin',
          quantity: _d('4'),
          precision: 0,
          unitCost: _d('310'),
        ),
        PurchaseLineDraft(
          variantId: 'v-kg',
          quantity: _d('1.25'),
          precision: 3,
          unitCost: _d('92.3333'),
          taxProfile: TaxProfile.iva0,
          discount: DiscountInput(DiscountType.amount, _d('1')),
        ),
      ],
    );
    final expected = {
      'supplierId': 'sup-1',
      'warehouseId': 'w-1',
      'notes': 'Entregar por la mañana',
      'expectedDate': '2027-01-15',
      'items': [
        {'variantId': 'v-pin', 'quantity': '4', 'unitCost': '310.0000'},
        {
          'variantId': 'v-kg',
          'quantity': '1.250',
          'unitCost': '92.3333',
          'taxProfile': 'IVA_0',
          'discount': {'type': 'amount', 'value': '1.00'},
        },
      ],
    };
    await backend.api.create(draft);
    expect(backend.adapter.last('POST', PurchasesApi.path).data, expected);
    final updated = await backend.api.update('po-1', draft);
    expect(updated.version, 2);
    expect(
      backend.adapter.last('PUT', purchaseOrderPath('po-1')).data,
      expected,
    );
    for (final method in ['POST', 'PUT']) {
      final path = method == 'POST'
          ? PurchasesApi.path
          : purchaseOrderPath('po-1');
      expect(
        backend.adapter.last(method, path).headers['Idempotency-Key'],
        isNull,
      );
    }
  });

  test('authorize, close y cancel mandan versión o motivo con '
      'Idempotency-Key', () async {
    backend.adapter
      ..on(
        'POST',
        purchaseAuthorizePath('po-1'),
        (_) => FakeResponse(
          200,
          purchaseOrderDetailJson(status: 'authorized', version: 2),
        ),
      )
      ..on(
        'POST',
        purchaseClosePath('po-1'),
        (_) => FakeResponse(200, purchaseOrderDetailJson(status: 'closed')),
      )
      ..on(
        'POST',
        purchaseCancelPath('po-1'),
        (_) => FakeResponse(200, purchaseOrderDetailJson(status: 'cancelled')),
      );
    final authorized = await backend.api.authorize(
      'po-1',
      1,
      idempotencyKey: 'key-1',
    );
    expect(authorized.status, PurchaseOrderStatus.authorized);
    final authorize = backend.adapter.last(
      'POST',
      purchaseAuthorizePath('po-1'),
    );
    expect(authorize.data, {'version': 1});
    expect(authorize.headers['Idempotency-Key'], 'key-1');

    await backend.api.close(
      'po-1',
      ' El proveedor ya no surte ',
      idempotencyKey: 'key-2',
    );
    final close = backend.adapter.last('POST', purchaseClosePath('po-1'));
    expect(close.data, {'reason': 'El proveedor ya no surte'});
    expect(close.headers['Idempotency-Key'], 'key-2');

    final cancelled = await backend.api.cancel(
      'po-1',
      'Duplicada',
      idempotencyKey: 'key-3',
    );
    expect(cancelled.status, PurchaseOrderStatus.cancelled);
    final cancel = backend.adapter.last('POST', purchaseCancelPath('po-1'));
    expect(cancel.data, {'reason': 'Duplicada'});
    expect(cancel.headers['Idempotency-Key'], 'key-3');
  });

  test('receive manda partidas, factura y crédito; lee la recepción y sus '
      'movimientos', () async {
    backend.adapter.on(
      'POST',
      purchaseReceiptsPath('po-1'),
      (_) => FakeResponse(200, receiptOperationJson()),
    );
    final result = await backend.api.receive(
      'po-1',
      ReceiptDraft(
        items: [
          ReceiptLineDraft(itemId: 'pi-1', quantity: _d('2'), precision: 0),
          ReceiptLineDraft(itemId: 'pi-2', quantity: _d('0'), precision: 3),
        ],
        terms: const ReceiptTermsDraft(
          invoiceFolio: ' F-100 ',
          invoiceDate: '2026-12-20',
          paymentTerms: PaymentTerms.credit,
          creditDays: 30,
        ),
      ),
      idempotencyKey: 'key-1',
    );
    final request = backend.adapter.last('POST', purchaseReceiptsPath('po-1'));
    expect(request.data, {
      'items': [
        {'itemId': 'pi-1', 'quantity': '2'},
        {'itemId': 'pi-2', 'quantity': '0.000'},
      ],
      'invoiceFolio': 'F-100',
      'invoiceDate': '2026-12-20',
      'paymentTerms': 'credit',
      'creditDays': 30,
    });
    expect(request.headers['Idempotency-Key'], 'key-1');
    expect(result.receiptFolio, 'RC-MATRIZ-000001');
    expect(result.receiptId, 'gr-1');
    expect(result.document.status, PurchaseOrderStatus.partiallyReceived);
    expect(result.movements.single.type, MovementType.purchaseReceipt);
    expect(result.balances.single.onHand, _d('8'));
  });

  test('receive de contado no manda creditDays; sin condición la decide la '
      'API', () async {
    backend.adapter.on(
      'POST',
      purchaseReceiptsPath('po-1'),
      (_) => FakeResponse(200, receiptOperationJson(costs: false)),
    );
    final items = [
      ReceiptLineDraft(itemId: 'pi-1', quantity: _d('4'), precision: 0),
    ];
    await backend.api.receive(
      'po-1',
      ReceiptDraft(
        items: items,
        terms: const ReceiptTermsDraft(
          paymentTerms: PaymentTerms.cash,
          creditDays: 30,
        ),
      ),
      idempotencyKey: 'key-1',
    );
    expect(backend.adapter.last('POST', purchaseReceiptsPath('po-1')).data, {
      'items': [
        {'itemId': 'pi-1', 'quantity': '4'},
      ],
      'paymentTerms': 'cash',
    });
    final result = await backend.api.receive(
      'po-1',
      ReceiptDraft(items: items),
      idempotencyKey: 'key-2',
    );
    expect(backend.adapter.last('POST', purchaseReceiptsPath('po-1')).data, {
      'items': [
        {'itemId': 'pi-1', 'quantity': '4'},
      ],
    });
    expect(result.movements.single.unitCost, isNull);
  });

  test('receiveDirect manda proveedor, almacén, partidas y factura', () async {
    backend.adapter.on(
      'POST',
      PurchasesApi.directPath,
      (_) => FakeResponse(
        201,
        receiptOperationJson(
          document: purchaseOrderDetailJson(
            status: 'received',
            origin: 'direct',
          ),
        ),
      ),
    );
    final result = await backend.api.receiveDirect(
      DirectReceiptDraft(
        supplierId: 'sup-1',
        warehouseId: 'w-1',
        notes: ' ',
        items: [
          PurchaseLineDraft(
            variantId: 'v-pin',
            quantity: _d('1'),
            precision: 0,
            unitCost: _d('310'),
            taxProfile: TaxProfile.iva16,
          ),
        ],
        terms: const ReceiptTermsDraft(
          invoiceFolio: 'F-200',
          invoiceDate: '2026-12-29',
          paymentTerms: PaymentTerms.cash,
        ),
      ),
      idempotencyKey: 'key-1',
    );
    final request = backend.adapter.last('POST', PurchasesApi.directPath);
    expect(request.data, {
      'supplierId': 'sup-1',
      'warehouseId': 'w-1',
      'items': [
        {
          'variantId': 'v-pin',
          'quantity': '1',
          'unitCost': '310.0000',
          'taxProfile': 'IVA_16',
        },
      ],
      'invoiceFolio': 'F-200',
      'invoiceDate': '2026-12-29',
      'paymentTerms': 'cash',
    });
    expect(request.headers['Idempotency-Key'], 'key-1');
    expect(result.document.origin, PurchaseOrderOrigin.direct);
    expect(result.document.status, PurchaseOrderStatus.received);
  });

  test(
    'los errores salen como ApiError y PurchaseFailure los traduce',
    () async {
      backend.adapter.on(
        'POST',
        purchaseReceiptsPath('po-1'),
        (_) => FakeResponse(
          409,
          errorJson(
            409,
            'receipt_exceeds_pending',
            'Partida 1 (DEMOB-PIN-BL): se reciben 5 y quedan pendientes 4',
            extra: {'line': 1, 'sku': 'DEMOB-PIN-BL', 'pending': '4'},
          ),
        ),
      );
      try {
        await backend.api.receive(
          'po-1',
          ReceiptDraft(
            items: [
              ReceiptLineDraft(itemId: 'pi-1', quantity: _d('5'), precision: 0),
            ],
          ),
          idempotencyKey: 'key-1',
        );
        fail('Se esperaba un error');
      } on ApiError catch (e) {
        final failure = PurchaseFailure.from(e);
        expect(failure.code, 'receipt_exceeds_pending');
        expect(failure.line, 1);
        expect(failure.details['pending'], '4');
      }
    },
  );
}
