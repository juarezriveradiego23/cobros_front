import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/cash/data/cash_api.dart';
import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/pos/data/pos_api.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/sales/data/payments_api.dart';
import 'package:cobros_front/features/sales/data/refunds_api.dart';
import 'package:cobros_front/features/sales/data/sales_api.dart';
import 'package:cobros_front/features/sales/data/ticket_settings_api.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';

import '../../helpers/fake_inventory_api.dart' show pageJson;
import '../../helpers/fake_sales_api.dart';
import '../../helpers/routing_http_adapter.dart';

/// Las APIs de POS, ventas, pagos, ticket y caja leen las formas de respuesta
/// de FEAT-002 y arman las peticiones esperadas.
void main() {
  late FakeSalesBackend backend;

  setUp(() => backend = FakeSalesBackend());

  test(
    'POS: ajustes, formas de pago, búsqueda, por código y cotización',
    () async {
      final api = PosApi(backend.dio);
      backend.adapter
        ..on(
          'GET',
          posVariantsPath,
          (_) => FakeResponse(
            200,
            pageJson([
              posVariantJson(),
              posVariantJson(price: null),
            ], total: 35),
          ),
        )
        ..on(
          'GET',
          posByCodePath('7501055363063'),
          (_) => FakeResponse(200, posVariantJson()),
        )
        ..on('POST', posQuotePath, (_) => FakeResponse(200, quoteJson()));

      final settings = await api.settings();
      expect(settings.discountLimitPercent, Decimal.parse('10'));
      expect((await api.paymentMethods()).map((m) => m.code), [
        'cash',
        'card',
        'transfer',
      ]);

      final page = await api.search(search: '  ${'x' * 70}  ');
      expect(backend.adapter.last('GET', posVariantsPath).queryParameters, {
        'search': 'x' * 60,
        'page': 1,
        'pageSize': 20,
      });
      expect(page.hasMore, isTrue);
      expect(page.items.first.sellable, isTrue);
      expect(page.items.last.price, isNull);
      expect(page.items.last.sellable, isFalse);
      await api.search(search: '   ');
      expect(
        backend.adapter.last('GET', posVariantsPath).queryParameters.keys,
        isNot(contains('search')),
      );

      final variant = await api.byCode(' 7501055363063 ');
      expect(variant.taxProfile, TaxProfile.iva16);
      final line = variant.toCartLine(Decimal.one);
      expect(line.unitPrice, Decimal.parse('116'));

      final cart = Cart(
        lines: [
          line.copyWith(
            discount: () =>
                DiscountInput(DiscountType.percent, Decimal.fromInt(10)),
          ),
        ],
        globalDiscount: DiscountInput(DiscountType.percent, Decimal.fromInt(5)),
      );
      final quote = await api.quote(cart);
      expect(backend.adapter.last('POST', posQuotePath).data, {
        'items': [
          {
            'variantId': 'v-1',
            'quantity': '1',
            'discount': {'type': 'percent', 'value': '10.00'},
          },
        ],
        'globalDiscount': {'type': 'percent', 'value': '5.00'},
      });
      expect(quote.total.toStringAsFixed(2), '252.40');
      expect(quote.lines, hasLength(3));
      expect(quote.lines[1].unit.precision, 3);
      expect(quote.lines[1].onHand, Decimal.parse('0.5'));
      expect(quote.lines[1].stockWarning, isTrue);
      expect(quote.taxDetails.first.taxProfile, TaxProfile.iva16);
    },
  );

  test('ventas: confirmar con supervisor solo en la petición, listar, ver y '
      'cancelar', () async {
    final api = SalesApi(backend.dio);
    backend.adapter
      ..on('POST', SalesApi.path, (_) => FakeResponse(201, saleDetailJson()))
      ..on(
        'GET',
        SalesApi.path,
        (_) => FakeResponse(200, pageJson([saleSummaryJson()])),
      )
      ..on(
        'GET',
        salePath('sale-1'),
        (_) => FakeResponse(200, saleDetailJson()),
      )
      ..on(
        'POST',
        saleCancelPath('sale-1'),
        (_) => FakeResponse(200, saleDetailJson(status: 'cancelled')),
      );

    final body = {'items': <Object>[], 'expectedTotal': '252.40'};
    final sale = await api.confirm(
      body,
      idempotencyKey: 'key-1',
      supervisor: const SupervisorCredentials(
        username: ' Gerente ',
        pin: '123456',
      ),
    );
    final request = backend.adapter.last('POST', SalesApi.path);
    expect(request.headers['Idempotency-Key'], 'key-1');
    expect(request.data, {
      ...body,
      'supervisor': {'username': 'gerente', 'pin': '123456'},
    });
    expect(body.containsKey('supervisor'), isFalse);
    expect(sale.folio, 'MATRIZ-000123');
    expect(sale.changeAmount.toStringAsFixed(2), '47.60');
    expect(sale.payments.map((p) => p.method), [
      PaymentMethod.card,
      PaymentMethod.cash,
    ]);
    expect(sale.lines.first.onHand, isNull);
    expect(sale.ticket.footer, contains('\n'));
    expect(sale.cashSessionOpen, isTrue);

    final page = await api.list(
      status: SaleStatus.completed,
      paymentMethod: PaymentMethod.cash,
      hasPendingTransfer: false,
      folio: ' matriz-0001 ',
    );
    expect(backend.adapter.last('GET', SalesApi.path).queryParameters, {
      'status': 'completed',
      'paymentMethod': 'cash',
      'hasPendingTransfer': 'false',
      'folio': 'matriz-0001',
      'page': 1,
      'pageSize': 20,
    });
    expect(page.items.single.paymentMethods, [
      PaymentMethod.card,
      PaymentMethod.cash,
    ]);

    expect((await api.get('sale-1')).isCancelled, isFalse);
    final cancelled = await api.cancel(
      'sale-1',
      reason: ' Devolución ',
      idempotencyKey: 'key-2',
    );
    expect(backend.adapter.last('POST', saleCancelPath('sale-1')).data, {
      'reason': 'Devolución',
    });
    expect(cancelled.isCancelled, isTrue);
    expect(cancelled.cancellation!.reason, 'El cliente devolvió el producto');
  });

  test('pagos y datos del ticket', () async {
    const pending = '${PaymentsApi.path}/pending-transfers';
    backend.adapter
      ..on(
        'GET',
        pending,
        (_) => FakeResponse(200, pageJson([pendingTransferJson()])),
      )
      ..on(
        'POST',
        '${PaymentsApi.path}/p-3/verify',
        (_) => FakeResponse(200, paymentDecisionJson()),
      )
      ..on(
        'POST',
        '${PaymentsApi.path}/p-3/reject',
        (_) => FakeResponse(200, paymentDecisionJson(status: 'rejected')),
      )
      ..on(
        'GET',
        TicketSettingsApi.path,
        (_) => FakeResponse(200, ticketSettingsJson()),
      )
      ..on(
        'PUT',
        '${TicketSettingsApi.path}/branches/b-1',
        (_) => FakeResponse(200, ticketSettingsJson()),
      );
    final payments = PaymentsApi(backend.dio);
    expect(
      (await payments.pendingTransfers()).items.single.reference,
      'SPEI 0042',
    );
    final verified = await payments.verify('p-3', idempotencyKey: 'key-1');
    expect(verified.status, PaymentStatus.verified);
    expect(verified.folio, 'MATRIZ-000124');
    await payments.reject('p-3', reason: ' No llegó ', idempotencyKey: 'key-2');
    final reject = backend.adapter.last(
      'POST',
      '${PaymentsApi.path}/p-3/reject',
    );
    expect(reject.data, {'reason': 'No llegó'});
    expect(reject.headers['Idempotency-Key'], 'key-2');

    final ticket = TicketSettingsApi(backend.dio);
    expect((await ticket.get()).branches.single.phone, '55 1234 5678');
    await ticket.updateBranch('b-1', {'phone': null});
    expect(
      backend.adapter
          .last('PUT', '${TicketSettingsApi.path}/branches/b-1')
          .data,
      {'phone': null},
    );
  });

  test('reembolsos: listar por estado, completar y rechazar; refund_rejected '
      'y refunds[] en el detalle', () async {
    backend.adapter
      ..on(
        'GET',
        RefundsApi.path,
        (_) => FakeResponse(200, pageJson([refundRowJson()])),
      )
      ..on(
        'POST',
        refundCompletePath('r-1'),
        (_) => FakeResponse(
          200,
          refundRowJson(status: 'completed', completionMethod: 'cash'),
        ),
      )
      ..on(
        'POST',
        refundRejectPath('r-1'),
        (_) => FakeResponse(
          200,
          refundRowJson(status: 'rejected', rejectionReason: 'No'),
        ),
      );
    final api = RefundsApi(backend.dio);
    final page = await api.list(status: RefundStatus.completed);
    expect(backend.adapter.last('GET', RefundsApi.path).uri.queryParameters, {
      'status': 'completed',
      'page': '1',
      'pageSize': '20',
    });
    final row = page.items.single;
    expect(row.status, RefundStatus.pending);
    expect(row.method, PaymentMethod.transfer);
    expect(row.amount, Decimal.parse('60'));
    expect(row.paymentReference, 'SPEI 0042');
    expect(row.cashRegisterName, 'Caja 1');
    final completed = await api.complete(
      'r-1',
      method: RefundMethod.cash,
      reference: '  ',
      notes: ' Recibo 12 ',
      idempotencyKey: 'key-1',
    );
    expect(completed.completionMethod, RefundMethod.cash);
    final complete = backend.adapter.last('POST', refundCompletePath('r-1'));
    expect(complete.data, {'method': 'cash', 'notes': 'Recibo 12'});
    expect(complete.headers['Idempotency-Key'], 'key-1');
    final rejected = await api.reject(
      'r-1',
      reason: ' No ',
      idempotencyKey: 'key-2',
    );
    expect(rejected.status, RefundStatus.rejected);
    expect(backend.adapter.last('POST', refundRejectPath('r-1')).data, {
      'reason': 'No',
    });

    final detail = SaleDetail.fromJson(
      saleDetailJson(
        status: 'cancelled',
        payments: [
          salePaymentJson(
            id: 'p-3',
            method: 'transfer',
            amount: '60.00',
            status: 'refund_rejected',
          ),
        ],
        refunds: [saleRefundJson(status: 'rejected', rejectionReason: 'No')],
      ),
    );
    expect(detail.payments.single.status, PaymentStatus.refundRejected);
    expect(detail.payments.single.status.label, 'Devolución no procede');
    expect(detail.refunds.single.rejectionReason, 'No');
    expect(detail.flags.hasPendingRefund, isFalse);
    expect(
      SaleDetail.fromJson(saleDetailJson(refunds: [saleRefundJson()]))
          .flags
          .hasPendingRefund,
      isTrue,
    );
  });

  test(
    'caja: sesión actual, abrir, movimiento, cerrar, corte y cajas',
    () async {
      final api = CashApi(backend.dio);
      backend.adapter
        ..on(
          'GET',
          CashApi.registersPath,
          (_) => FakeResponse(200, [
            cashRegisterJson(),
            cashRegisterJson(
              id: 'cr-2',
              openSession: {
                'id': 's-9',
                'cashier': cashierJson(),
                'openedAt': cashDate,
              },
            ),
          ]),
        )
        ..on(
          'POST',
          CashApi.sessionsPath,
          (_) => FakeResponse(201, cashSessionJson()),
        )
        ..on(
          'POST',
          cashMovementsPath('s-1'),
          (_) => FakeResponse(201, cashMovementJson()),
        )
        ..on(
          'POST',
          cashClosePath('s-1'),
          (_) => FakeResponse(200, cashSessionJson(status: 'closed')),
        )
        ..on(
          'GET',
          cashReportPath('s-1'),
          (_) => FakeResponse(200, cashReportJson()),
        )
        ..on(
          'GET',
          CashApi.sessionsPath,
          (_) =>
              FakeResponse(200, pageJson([cashSessionJson(status: 'closed')])),
        );

      final current = await api.current();
      expect(current!.isOpen, isTrue);
      expect(current.expectedCash.toStringAsFixed(2), '600.00');
      backend.withoutSession();
      expect(await api.current(), isNull);

      final registers = await api.registers(includeInactive: true);
      expect(
        backend.adapter.last('GET', CashApi.registersPath).queryParameters,
        {'includeInactive': 'true'},
      );
      expect(registers.map((r) => r.isFree), [true, false]);

      await api.open('cr-1', Decimal.zero, idempotencyKey: 'key-1');
      expect(backend.adapter.last('POST', CashApi.sessionsPath).data, {
        'cashRegisterId': 'cr-1',
        'openingFloat': '0.00',
      });

      final movement = await api.movement(
        's-1',
        type: CashMovementType.withdrawal,
        amount: Decimal.fromInt(100),
        reason: ' Pago ',
        idempotencyKey: 'key-2',
      );
      expect(backend.adapter.last('POST', cashMovementsPath('s-1')).data, {
        'type': 'out',
        'amount': '100.00',
        'reason': 'Pago',
      });
      expect(movement.type, CashMovementType.withdrawal);

      final closed = await api.close(
        's-1',
        countedCash: Decimal.parse('590'),
        notes: '   ',
        idempotencyKey: 'key-3',
      );
      expect(backend.adapter.last('POST', cashClosePath('s-1')).data, {
        'countedCash': '590.00',
      });
      expect(closed.isOpen, isFalse);
      expect(differenceLabel(closed.difference!), 'Faltante \$10.00');

      final report = await api.report('s-1');
      expect(report.preliminary, isFalse);
      expect(report.cash.expectedCash.toStringAsFixed(2), '600.00');
      expect(report.payments.map((p) => p.name), [
        'Efectivo',
        'Tarjeta',
        'Transferencia',
      ]);
      expect(report.movements.first.cashSessionId, isNull);
      expect(report.difference!.toStringAsFixed(2), '-10.00');

      await api.sessions(
        status: CashSessionStatus.closed,
        cashierId: 'u-1',
        pageSize: 1,
      );
      expect(
        backend.adapter.last('GET', CashApi.sessionsPath).queryParameters,
        {'status': 'closed', 'cashierId': 'u-1', 'page': 1, 'pageSize': 1},
      );
    },
  );
}
