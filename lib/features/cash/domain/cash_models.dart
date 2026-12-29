/// Modelos de cajas, sesiones y movimientos de efectivo
/// (`/api/v1/cash-registers`, `/api/v1/cash-sessions`, design §5.5). Dart
/// puro: importes con [Decimal].
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';

Map<String, dynamic> _map(Object? value) => value as Map<String, dynamic>;

DateTime? _dateOrNull(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

Decimal? _moneyOrNull(Object? value) =>
    value == null ? null : moneyFromJson(value);

/// Sucursal, caja o almacén (`{ id, code, name }`).
class NamedRef {
  const NamedRef({required this.id, required this.code, required this.name});

  factory NamedRef.fromJson(Map<String, dynamic> json) => NamedRef(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
  );

  final String id;
  final String code;
  final String name;
}

/// Cajero con su nombre para mostrar (empleado o, sin él, el usuario).
class CashierRef {
  const CashierRef({
    required this.id,
    required this.username,
    required this.displayName,
  });

  factory CashierRef.fromJson(Map<String, dynamic> json) => CashierRef(
    id: json['id'] as String,
    username: json['username'] as String,
    displayName: json['displayName'] as String,
  );

  final String id;
  final String username;
  final String displayName;
}

/// Sesión abierta de una caja, en la lista de cajas.
class OpenSessionRef {
  const OpenSessionRef({
    required this.id,
    required this.cashier,
    required this.openedAt,
  });

  factory OpenSessionRef.fromJson(Map<String, dynamic> json) => OpenSessionRef(
    id: json['id'] as String,
    cashier: CashierRef.fromJson(_map(json['cashier'])),
    openedAt: DateTime.parse(json['openedAt'] as String),
  );

  final String id;
  final CashierRef cashier;
  final DateTime openedAt;
}

class CashRegisterView {
  const CashRegisterView({
    required this.id,
    required this.code,
    required this.name,
    required this.isActive,
    required this.branch,
    required this.warehouse,
    required this.createdAt,
    required this.updatedAt,
    this.deactivatedAt,
    this.openSession,
  });

  factory CashRegisterView.fromJson(Map<String, dynamic> json) =>
      CashRegisterView(
        id: json['id'] as String,
        code: json['code'] as String,
        name: json['name'] as String,
        isActive: json['isActive'] as bool,
        deactivatedAt: _dateOrNull(json['deactivatedAt']),
        branch: NamedRef.fromJson(_map(json['branch'])),
        warehouse: NamedRef.fromJson(_map(json['warehouse'])),
        openSession: json['openSession'] == null
            ? null
            : OpenSessionRef.fromJson(_map(json['openSession'])),
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  final String id;
  final String code;
  final String name;
  final bool isActive;
  final DateTime? deactivatedAt;
  final NamedRef branch;
  final NamedRef warehouse;
  final OpenSessionRef? openSession;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Activa y sin sesión abierta: se puede abrir.
  bool get isFree => isActive && openSession == null;
}

/// Datos para crear o editar una caja.
class CashRegisterDraft {
  const CashRegisterDraft({
    required this.name,
    this.code,
    this.branchId,
    this.warehouseId,
  });

  /// Solo al crear.
  final String? code;
  final String name;

  /// Solo al crear.
  final String? branchId;
  final String? warehouseId;

  Map<String, dynamic> toCreateJson() => {
    'code': code,
    'name': name,
    'branchId': branchId,
    'warehouseId': ?warehouseId,
  };

  Map<String, dynamic> toUpdateJson() => {
    'name': name,
    'warehouseId': ?warehouseId,
  };
}

enum CashSessionStatus {
  open('Abierta'),
  closed('Cerrada');

  const CashSessionStatus(this.label);

  final String label;

  String get apiValue => name;

  static CashSessionStatus fromApi(String value) => values.byName(value);
}

class CashSessionView {
  const CashSessionView({
    required this.id,
    required this.status,
    required this.cashRegister,
    required this.branch,
    required this.warehouse,
    required this.cashier,
    required this.openedAt,
    required this.openingFloat,
    required this.salesCount,
    required this.salesTotal,
    required this.expectedCash,
    this.closedAt,
    this.closedBy,
    this.closeReason,
    this.countedCash,
    this.difference,
    this.closeNotes,
  });

  factory CashSessionView.fromJson(Map<String, dynamic> json) =>
      CashSessionView(
        id: json['id'] as String,
        status: CashSessionStatus.fromApi(json['status'] as String),
        cashRegister: NamedRef.fromJson(_map(json['cashRegister'])),
        branch: NamedRef.fromJson(_map(json['branch'])),
        warehouse: NamedRef.fromJson(_map(json['warehouse'])),
        cashier: CashierRef.fromJson(_map(json['cashier'])),
        openedAt: DateTime.parse(json['openedAt'] as String),
        openingFloat: moneyFromJson(json['openingFloat']),
        salesCount: json['salesCount'] as int,
        salesTotal: moneyFromJson(json['salesTotal']),
        expectedCash: moneyFromJson(json['expectedCash']),
        closedAt: _dateOrNull(json['closedAt']),
        closedBy: ActorRef.fromJsonOrNull(json['closedBy']),
        closeReason: json['closeReason'] as String?,
        countedCash: _moneyOrNull(json['countedCash']),
        difference: _moneyOrNull(json['difference']),
        closeNotes: json['closeNotes'] as String?,
      );

  final String id;
  final CashSessionStatus status;
  final NamedRef cashRegister;
  final NamedRef branch;
  final NamedRef warehouse;
  final CashierRef cashier;
  final DateTime openedAt;
  final Decimal openingFloat;

  /// Ventas completadas de la sesión.
  final int salesCount;
  final Decimal salesTotal;

  /// En vivo si está abierta; el guardado al cerrar si está cerrada.
  final Decimal expectedCash;
  final DateTime? closedAt;
  final ActorRef? closedBy;
  final String? closeReason;
  final Decimal? countedCash;

  /// Contado − esperado: negativo es faltante.
  final Decimal? difference;
  final String? closeNotes;

  bool get isOpen => status == CashSessionStatus.open;
}

typedef CashSessionPage = InventoryPage<CashSessionView>;

/// "Sobrante $x", "Faltante $x" o "Sin diferencia".
String differenceLabel(Decimal difference) {
  if (difference > Decimal.zero) return 'Sobrante ${formatMxn(difference)}';
  if (difference < Decimal.zero) return 'Faltante ${formatMxn(-difference)}';
  return 'Sin diferencia';
}

enum CashMovementType {
  deposit('in', 'Entrada'),
  withdrawal('out', 'Retiro');

  const CashMovementType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static CashMovementType fromApi(String value) =>
      values.firstWhere((t) => t.apiValue == value);
}

/// Entrada o retiro de efectivo; [amount] sin signo.
class CashMovementView {
  const CashMovementView({
    required this.id,
    required this.type,
    required this.amount,
    required this.reason,
    required this.createdAt,
    required this.createdBy,
    this.cashSessionId,
  });

  factory CashMovementView.fromJson(Map<String, dynamic> json) =>
      CashMovementView(
        id: json['id'] as String,
        cashSessionId: json['cashSessionId'] as String?,
        type: CashMovementType.fromApi(json['type'] as String),
        amount: moneyFromJson(json['amount']),
        reason: json['reason'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        createdBy: ActorRef.fromJson(_map(json['createdBy'])),
      );

  final String id;

  /// No viene en los movimientos del corte.
  final String? cashSessionId;
  final CashMovementType type;
  final Decimal amount;
  final String reason;
  final DateTime createdAt;
  final ActorRef createdBy;
}
