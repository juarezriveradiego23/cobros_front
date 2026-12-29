/// Modelos de ventas, pagos y datos del ticket (`/api/v1/sales`,
/// `/api/v1/payments`, `/api/v1/ticket-settings`, design §5.5, §15.2). Dart
/// puro: importes con [Decimal].
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';

Map<String, dynamic> _map(Object? value) => value as Map<String, dynamic>;

DateTime? _dateOrNull(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

/// Usuario y PIN de quien autoriza. Solo vive en memoria: nunca se guarda en
/// el carrito ni en el cobro pendiente.
class SupervisorCredentials {
  const SupervisorCredentials({required this.username, required this.pin});

  final String username;
  final String pin;

  Map<String, dynamic> toJson() => {
    'username': username.trim().toLowerCase(),
    'pin': pin,
  };

  @override
  String toString() => 'SupervisorCredentials($username)';
}

enum SaleStatus {
  completed('Completada'),
  cancelled('Cancelada');

  const SaleStatus(this.label);

  final String label;

  String get apiValue => name;

  static SaleStatus fromApi(String value) => values.byName(value);
}

enum PaymentStatus {
  completed('completed', 'Cobrado'),
  pendingVerification('pending_verification', 'Por verificar'),
  verified('verified', 'Verificada'),
  rejected('rejected', 'Rechazada'),
  voided('voided', 'Anulado'),
  cancelled('cancelled', 'Cancelada'),
  refunded('refunded', 'Devuelto'),
  refundPending('refund_pending', 'Devolución pendiente'),
  refundRejected('refund_rejected', 'Devolución no procede');

  const PaymentStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PaymentStatus fromApi(String value) =>
      values.firstWhere((s) => s.apiValue == value);
}

/// Pago de una venta.
class SalePayment {
  const SalePayment({
    required this.id,
    required this.line,
    required this.method,
    required this.methodName,
    required this.amount,
    required this.tendered,
    required this.changeAmount,
    required this.status,
    required this.statusChangedAt,
    this.reference,
  });

  factory SalePayment.fromJson(Map<String, dynamic> json) => SalePayment(
    id: json['id'] as String,
    line: json['line'] as int,
    method: PaymentMethod.fromApi(json['method'] as String),
    methodName: json['methodName'] as String,
    amount: moneyFromJson(json['amount']),
    tendered: moneyFromJson(json['tendered']),
    changeAmount: moneyFromJson(json['changeAmount']),
    reference: json['reference'] as String?,
    status: PaymentStatus.fromApi(json['status'] as String),
    statusChangedAt: DateTime.parse(json['statusChangedAt'] as String),
  );

  final String id;
  final int line;
  final PaymentMethod method;
  final String methodName;

  /// Monto aplicado a la venta.
  final Decimal amount;

  /// Lo que entregó el cliente.
  final Decimal tendered;
  final Decimal changeAmount;

  /// Completa (quien ve la venta la necesita para conciliar).
  final String? reference;
  final PaymentStatus status;
  final DateTime statusChangedAt;
}

/// Respuesta de verificar o rechazar una transferencia.
class PaymentDecisionView extends SalePayment {
  const PaymentDecisionView({
    required super.id,
    required super.line,
    required super.method,
    required super.methodName,
    required super.amount,
    required super.tendered,
    required super.changeAmount,
    required super.status,
    required super.statusChangedAt,
    super.reference,
    required this.saleId,
    required this.folio,
  });

  factory PaymentDecisionView.fromJson(Map<String, dynamic> json) {
    final p = SalePayment.fromJson(json);
    return PaymentDecisionView(
      id: p.id,
      line: p.line,
      method: p.method,
      methodName: p.methodName,
      amount: p.amount,
      tendered: p.tendered,
      changeAmount: p.changeAmount,
      reference: p.reference,
      status: p.status,
      statusChangedAt: p.statusChangedAt,
      saleId: json['saleId'] as String,
      folio: json['folio'] as String,
    );
  }

  final String saleId;
  final String folio;
}

class SaleFlags {
  const SaleFlags({
    required this.hasRejectedPayment,
    required this.hasPendingTransfer,
    this.hasPendingRefund = false,
  });

  factory SaleFlags.fromJson(Map<String, dynamic> json) => SaleFlags(
    hasRejectedPayment: json['hasRejectedPayment'] as bool,
    hasPendingTransfer: json['hasPendingTransfer'] as bool,
    hasPendingRefund: json['hasPendingRefund'] as bool? ?? false,
  );

  final bool hasRejectedPayment;
  final bool hasPendingTransfer;

  /// Algún pago espera su reembolso.
  final bool hasPendingRefund;
}

/// Estado de un reembolso.
enum RefundStatus {
  pending('pending', 'Pendiente'),
  completed('completed', 'Completado'),
  rejected('rejected', 'No procede');

  const RefundStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static RefundStatus fromApi(String value) =>
      values.firstWhere((s) => s.apiValue == value);
}

/// Cómo se devolvió un reembolso.
enum RefundMethod {
  transfer('transfer', 'Transferencia'),
  cash('cash', 'Efectivo');

  const RefundMethod(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static RefundMethod? fromApiOrNull(Object? value) =>
      value == null ? null : values.firstWhere((m) => m.apiValue == value);
}

/// Reembolso de una venta cancelada (detalle de la venta).
class SaleRefund {
  const SaleRefund({
    required this.id,
    required this.paymentId,
    required this.paymentLine,
    required this.method,
    required this.amount,
    required this.status,
    this.completionMethod,
    this.completionReference,
    this.completedAt,
    this.rejectedAt,
    this.rejectionReason,
  });

  factory SaleRefund.fromJson(Map<String, dynamic> json) => SaleRefund(
    id: json['id'] as String,
    paymentId: json['paymentId'] as String,
    paymentLine: json['paymentLine'] as int,
    method: PaymentMethod.fromApi(json['method'] as String),
    amount: moneyFromJson(json['amount']),
    status: RefundStatus.fromApi(json['status'] as String),
    completionMethod: RefundMethod.fromApiOrNull(json['completionMethod']),
    completionReference: json['completionReference'] as String?,
    completedAt: _dateOrNull(json['completedAt']),
    rejectedAt: _dateOrNull(json['rejectedAt']),
    rejectionReason: json['rejectionReason'] as String?,
  );

  final String id;
  final String paymentId;
  final int paymentLine;

  /// Forma del pago original.
  final PaymentMethod method;
  final Decimal amount;
  final RefundStatus status;

  /// `null` en el efectivo de la cancelación y mientras está pendiente.
  final RefundMethod? completionMethod;

  /// Completa; la app la muestra enmascarada.
  final String? completionReference;
  final DateTime? completedAt;
  final DateTime? rejectedAt;
  final String? rejectionReason;
}

/// Renglón de `GET /refunds` y respuesta de completar o rechazar.
class RefundRow extends SaleRefund {
  const RefundRow({
    required super.id,
    required super.paymentId,
    required super.paymentLine,
    required super.method,
    required super.amount,
    required super.status,
    super.completionMethod,
    super.completionReference,
    super.completedAt,
    super.rejectedAt,
    super.rejectionReason,
    required this.saleId,
    required this.folio,
    required this.reason,
    required this.createdAt,
    required this.cashRegisterName,
    this.paymentReference,
    this.completionNotes,
  });

  factory RefundRow.fromJson(Map<String, dynamic> json) {
    final r = SaleRefund.fromJson(json);
    return RefundRow(
      id: r.id,
      paymentId: r.paymentId,
      paymentLine: r.paymentLine,
      method: r.method,
      amount: r.amount,
      status: r.status,
      completionMethod: r.completionMethod,
      completionReference: r.completionReference,
      completedAt: r.completedAt,
      rejectedAt: r.rejectedAt,
      rejectionReason: r.rejectionReason,
      saleId: json['saleId'] as String,
      folio: json['folio'] as String,
      reason: json['reason'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      cashRegisterName: _map(json['cashRegister'])['name'] as String,
      paymentReference: json['paymentReference'] as String?,
      completionNotes: json['completionNotes'] as String?,
    );
  }

  final String saleId;
  final String folio;

  /// Motivo de la cancelación.
  final String reason;

  /// Fecha de la cancelación.
  final DateTime createdAt;
  final String cashRegisterName;
  final String? paymentReference;
  final String? completionNotes;
}

typedef RefundPage = InventoryPage<RefundRow>;

/// Datos vigentes del ticket en el detalle de venta y en el corte.
class TicketInfo {
  const TicketInfo({
    required this.tradeName,
    required this.branchName,
    this.footer,
    this.address,
    this.phone,
  });

  factory TicketInfo.fromJson(Map<String, dynamic> json) => TicketInfo(
    tradeName: json['tradeName'] as String,
    footer: json['footer'] as String?,
    branchName: json['branchName'] as String,
    address: json['address'] as String?,
    phone: json['phone'] as String?,
  );

  /// Nombre comercial o, sin él, el de la organización.
  final String tradeName;

  /// Hasta 5 renglones separados por `\n`.
  final String? footer;
  final String branchName;
  final String? address;
  final String? phone;
}

class DiscountAuthorization {
  const DiscountAuthorization({
    required this.authorizedBy,
    required this.maxDiscountPercent,
    required this.limitPercent,
  });

  factory DiscountAuthorization.fromJson(Map<String, dynamic> json) =>
      DiscountAuthorization(
        authorizedBy: ActorRef.fromJson(_map(json['authorizedBy'])),
        maxDiscountPercent: moneyFromJson(json['maxDiscountPercent']),
        limitPercent: moneyFromJson(json['limitPercent']),
      );

  final ActorRef authorizedBy;
  final Decimal maxDiscountPercent;
  final Decimal limitPercent;
}

class SaleCancellation {
  const SaleCancellation({
    required this.cancelledAt,
    required this.cancelledBy,
    required this.authorizedBy,
    required this.reason,
  });

  factory SaleCancellation.fromJson(Map<String, dynamic> json) =>
      SaleCancellation(
        cancelledAt: DateTime.parse(json['cancelledAt'] as String),
        cancelledBy: ActorRef.fromJson(_map(json['cancelledBy'])),
        authorizedBy: ActorRef.fromJson(_map(json['authorizedBy'])),
        reason: json['reason'] as String,
      );

  final DateTime cancelledAt;
  final ActorRef cancelledBy;
  final ActorRef authorizedBy;
  final String reason;
}

/// Detalle de una venta (respuesta de confirmar, cancelar y `GET /sales/:id`).
/// Las partidas son [QuoteLine] sin `onHand`; `stockWarning` indica que la
/// existencia quedó negativa.
class SaleDetail {
  const SaleDetail({
    required this.id,
    required this.folio,
    required this.status,
    required this.origin,
    required this.createdAt,
    required this.branch,
    required this.cashRegister,
    required this.cashSessionId,
    required this.cashSessionOpen,
    required this.warehouse,
    required this.cashier,
    required this.lines,
    required this.subtotal,
    required this.discountTotal,
    required this.taxTotal,
    required this.total,
    required this.cashReceived,
    required this.changeAmount,
    required this.taxDetails,
    required this.payments,
    required this.balanceDue,
    required this.flags,
    required this.ticket,
    this.refunds = const [],
    this.clientCreatedAt,
    this.deviceId,
    this.globalDiscount,
    this.discountAuthorization,
    this.cancellation,
  });

  factory SaleDetail.fromJson(Map<String, dynamic> json) {
    final session = _map(json['cashSession']);
    return SaleDetail(
      id: json['id'] as String,
      folio: json['folio'] as String,
      status: SaleStatus.fromApi(json['status'] as String),
      origin: json['origin'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      clientCreatedAt: _dateOrNull(json['clientCreatedAt']),
      deviceId: json['deviceId'] as String?,
      branch: NamedRef.fromJson(_map(json['branch'])),
      cashRegister: NamedRef.fromJson(_map(json['cashRegister'])),
      cashSessionId: session['id'] as String,
      cashSessionOpen: session['isOpen'] as bool,
      warehouse: NamedRef.fromJson(_map(json['warehouse'])),
      cashier: CashierRef.fromJson(_map(json['cashier'])),
      lines: [
        for (final l in json['lines'] as List<dynamic>)
          QuoteLine.fromJson(_map(l)),
      ],
      globalDiscount: DiscountView.fromJsonOrNull(json['globalDiscount']),
      subtotal: moneyFromJson(json['subtotal']),
      discountTotal: moneyFromJson(json['discountTotal']),
      taxTotal: moneyFromJson(json['taxTotal']),
      total: moneyFromJson(json['total']),
      cashReceived: moneyFromJson(json['cashReceived']),
      changeAmount: moneyFromJson(json['changeAmount']),
      taxDetails: [
        for (final t in json['taxDetails'] as List<dynamic>)
          TaxDetail.fromJson(_map(t)),
      ],
      payments: [
        for (final p in json['payments'] as List<dynamic>)
          SalePayment.fromJson(_map(p)),
      ],
      refunds: [
        for (final r in json['refunds'] as List<dynamic>? ?? const [])
          SaleRefund.fromJson(_map(r)),
      ],
      balanceDue: moneyFromJson(json['balanceDue']),
      flags: SaleFlags.fromJson(_map(json['flags'])),
      discountAuthorization: json['discountAuthorization'] == null
          ? null
          : DiscountAuthorization.fromJson(_map(json['discountAuthorization'])),
      cancellation: json['cancellation'] == null
          ? null
          : SaleCancellation.fromJson(_map(json['cancellation'])),
      ticket: TicketInfo.fromJson(_map(json['ticket'])),
    );
  }

  final String id;
  final String folio;
  final SaleStatus status;
  final String origin;
  final DateTime createdAt;
  final DateTime? clientCreatedAt;
  final String? deviceId;
  final NamedRef branch;
  final NamedRef cashRegister;
  final String cashSessionId;

  /// La sesión de la venta sigue abierta (solo así se puede cancelar).
  final bool cashSessionOpen;
  final NamedRef warehouse;
  final CashierRef cashier;
  final List<QuoteLine> lines;
  final DiscountView? globalDiscount;
  final Decimal subtotal;
  final Decimal discountTotal;
  final Decimal taxTotal;
  final Decimal total;
  final Decimal cashReceived;
  final Decimal changeAmount;
  final List<TaxDetail> taxDetails;
  final List<SalePayment> payments;

  /// Reembolsos de la cancelación, por pago.
  final List<SaleRefund> refunds;

  /// Σ de los pagos rechazados.
  final Decimal balanceDue;
  final SaleFlags flags;
  final DiscountAuthorization? discountAuthorization;
  final SaleCancellation? cancellation;
  final TicketInfo ticket;

  bool get isCancelled => status == SaleStatus.cancelled;
}

/// Fila de `GET /sales`.
class SaleSummary {
  const SaleSummary({
    required this.id,
    required this.folio,
    required this.createdAt,
    required this.cashRegisterId,
    required this.cashRegisterName,
    required this.cashier,
    required this.total,
    required this.status,
    required this.paymentMethods,
    required this.flags,
  });

  factory SaleSummary.fromJson(Map<String, dynamic> json) {
    final register = _map(json['cashRegister']);
    return SaleSummary(
      id: json['id'] as String,
      folio: json['folio'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      cashRegisterId: register['id'] as String,
      cashRegisterName: register['name'] as String,
      cashier: ActorRef.fromJson(_map(json['cashier'])),
      total: moneyFromJson(json['total']),
      status: SaleStatus.fromApi(json['status'] as String),
      paymentMethods: [
        for (final m in json['paymentMethods'] as List<dynamic>)
          PaymentMethod.fromApi(m as String),
      ],
      flags: SaleFlags.fromJson(_map(json['flags'])),
    );
  }

  final String id;
  final String folio;
  final DateTime createdAt;
  final String cashRegisterId;
  final String cashRegisterName;
  final ActorRef cashier;
  final Decimal total;
  final SaleStatus status;
  final List<PaymentMethod> paymentMethods;
  final SaleFlags flags;
}

typedef SalePage = InventoryPage<SaleSummary>;

/// Fila de `GET /payments/pending-transfers` (las más viejas primero).
class PendingTransfer {
  const PendingTransfer({
    required this.id,
    required this.saleId,
    required this.folio,
    required this.createdAt,
    required this.branchName,
    required this.cashRegisterName,
    required this.cashier,
    required this.amount,
    this.reference,
  });

  factory PendingTransfer.fromJson(Map<String, dynamic> json) =>
      PendingTransfer(
        id: json['id'] as String,
        saleId: json['saleId'] as String,
        folio: json['folio'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        branchName: _map(json['branch'])['name'] as String,
        cashRegisterName: _map(json['cashRegister'])['name'] as String,
        cashier: ActorRef.fromJson(_map(json['cashier'])),
        amount: moneyFromJson(json['amount']),
        reference: json['reference'] as String?,
      );

  final String id;
  final String saleId;
  final String folio;
  final DateTime createdAt;
  final String branchName;
  final String cashRegisterName;
  final ActorRef cashier;
  final Decimal amount;
  final String? reference;
}

typedef PendingTransferPage = InventoryPage<PendingTransfer>;

class BranchTicketSettings {
  const BranchTicketSettings({
    required this.id,
    required this.code,
    required this.name,
    this.address,
    this.phone,
  });

  factory BranchTicketSettings.fromJson(Map<String, dynamic> json) =>
      BranchTicketSettings(
        id: json['id'] as String,
        code: json['code'] as String,
        name: json['name'] as String,
        address: json['address'] as String?,
        phone: json['phone'] as String?,
      );

  final String id;
  final String code;
  final String name;
  final String? address;
  final String? phone;
}

/// `GET /ticket-settings` (y respuesta de los dos `PUT`).
class TicketSettings {
  const TicketSettings({
    required this.effectiveTradeName,
    required this.branches,
    this.tradeName,
    this.footer,
  });

  factory TicketSettings.fromJson(Map<String, dynamic> json) => TicketSettings(
    tradeName: json['tradeName'] as String?,
    effectiveTradeName: json['effectiveTradeName'] as String,
    footer: json['footer'] as String?,
    branches: [
      for (final b in json['branches'] as List<dynamic>)
        BranchTicketSettings.fromJson(_map(b)),
    ],
  );

  /// `null`: el ticket usa el nombre de la organización.
  final String? tradeName;
  final String effectiveTradeName;
  final String? footer;
  final List<BranchTicketSettings> branches;
}
