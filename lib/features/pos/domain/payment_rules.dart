/// Reglas de cobro en la app (design §9.1): el port de
/// `cobros_api/src/modules/sales/domain/payment-rules.ts`, los montos rápidos
/// de efectivo (RF-76) y la regla de Luhn. Dart puro.
library;

import 'package:decimal/decimal.dart';

enum PaymentMethod {
  cash('cash', 'Efectivo'),
  card('card', 'Tarjeta'),
  transfer('transfer', 'Transferencia');

  const PaymentMethod(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PaymentMethod fromApi(String value) =>
      values.firstWhere((m) => m.apiValue == value);
}

/// Pago capturado: lo que entrega el cliente y la referencia (tarjeta y
/// transferencia, ya sin espacios a los lados).
class PaymentInput {
  const PaymentInput(this.method, this.amount, {this.reference});

  final PaymentMethod method;
  final Decimal amount;
  final String? reference;

  /// Cuerpo de `payments[]` de `POST /sales`.
  Map<String, dynamic> toJson() => {
    'method': method.apiValue,
    'amount': amount.toStringAsFixed(2),
    if (method != PaymentMethod.cash) 'reference': reference,
  };
}

const int maxPayments = 5;

/// Número de autorización o referencia del voucher.
final RegExp cardReferencePattern = RegExp(r'^[A-Za-z0-9-]{1,32}$');

/// 1 a 64 caracteres imprimibles (ASCII y Latin-1).
final RegExp transferReferencePattern = RegExp(
  r'^[\x20-\x7E\u00A0-\u00FF]{1,64}$',
);

/// Aviso junto a la referencia de tarjeta y transferencia.
const String cardNumberWarning = 'No captures el número de la tarjeta';

enum PaymentShapeCode { validationFailed, cardDataNotAllowed }

class PaymentShapeProblem {
  const PaymentShapeProblem(this.code, this.message, {this.paymentLine});

  final PaymentShapeCode code;
  final String message;

  /// 1-based; `null` si el problema es de la lista completa.
  final int? paymentLine;
}

bool _passesLuhn(String digits) {
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    var n = digits.codeUnitAt(digits.length - 1 - i) - 0x30;
    if (i.isOdd) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
  }
  return sum % 10 == 0;
}

final RegExp _panPattern = RegExp(r'^[0-9]{13,19}$');

/// Una referencia de tarjeta que parece un número de tarjeta: 13 a 19 dígitos
/// que pasan Luhn. Solo aplica a tarjeta.
bool isLikelyCardNumber(String reference) =>
    _panPattern.hasMatch(reference) && _passesLuhn(reference);

/// Forma de los pagos: de 1 a 5, a lo sumo un efectivo, importes > 0,
/// referencia prohibida en efectivo y obligatoria en tarjeta y transferencia,
/// y ninguna tarjeta con un número de tarjeta. Mismos mensajes que la API.
PaymentShapeProblem? validatePaymentShape(List<PaymentInput> payments) {
  if (payments.isEmpty || payments.length > maxPayments) {
    return const PaymentShapeProblem(
      PaymentShapeCode.validationFailed,
      'Indica de 1 a $maxPayments pagos',
    );
  }
  if (payments.where((p) => p.method == PaymentMethod.cash).length > 1) {
    return const PaymentShapeProblem(
      PaymentShapeCode.validationFailed,
      'Solo se admite un pago en efectivo por venta',
    );
  }
  for (final (index, payment) in payments.indexed) {
    final paymentLine = index + 1;
    final reference = payment.reference;
    if (payment.amount <= Decimal.zero) {
      return PaymentShapeProblem(
        PaymentShapeCode.validationFailed,
        'El importe del pago debe ser mayor que 0',
        paymentLine: paymentLine,
      );
    }
    switch (payment.method) {
      case PaymentMethod.cash:
        if (reference != null) {
          return PaymentShapeProblem(
            PaymentShapeCode.validationFailed,
            'El pago en efectivo no lleva referencia',
            paymentLine: paymentLine,
          );
        }
      case PaymentMethod.card:
        if (reference == null || !cardReferencePattern.hasMatch(reference)) {
          return PaymentShapeProblem(
            PaymentShapeCode.validationFailed,
            'La referencia de la tarjeta debe tener de 1 a 32 letras, números '
            'o guiones',
            paymentLine: paymentLine,
          );
        }
        if (isLikelyCardNumber(reference)) {
          return PaymentShapeProblem(
            PaymentShapeCode.cardDataNotAllowed,
            'La referencia parece un número de tarjeta; captura solo el número '
            'de autorización',
            paymentLine: paymentLine,
          );
        }
      case PaymentMethod.transfer:
        if (reference == null ||
            !transferReferencePattern.hasMatch(reference)) {
          return PaymentShapeProblem(
            PaymentShapeCode.validationFailed,
            'La referencia de la transferencia debe tener de 1 a 64 '
            'caracteres',
            paymentLine: paymentLine,
          );
        }
    }
  }
  return null;
}

class AppliedPayment {
  const AppliedPayment({
    required this.line,
    required this.method,
    required this.amount,
    required this.tendered,
    required this.change,
  });

  /// 1-based, en el orden capturado.
  final int line;
  final PaymentMethod method;

  /// Monto aplicado a la venta (efectivo: recibido − cambio).
  final Decimal amount;

  /// Lo que entregó el cliente.
  final Decimal tendered;

  /// Cambio (solo efectivo; 0 en los demás).
  final Decimal change;
}

sealed class ApplyPaymentsResult {
  const ApplyPaymentsResult();
}

class PaymentsApplied extends ApplyPaymentsResult {
  const PaymentsApplied({
    required this.lines,
    required this.change,
    required this.cashReceived,
  });

  final List<AppliedPayment> lines;
  final Decimal change;

  /// Efectivo recibido (0 sin efectivo).
  final Decimal cashReceived;
}

/// Falta dinero: [missing] = total − Σ pagos.
class InsufficientPayment extends ApplyPaymentsResult {
  const InsufficientPayment(this.missing);

  final Decimal missing;
}

/// Tarjeta y transferencia suman más que el total (solo el efectivo da
/// cambio).
class NonCashOverpayment extends ApplyPaymentsResult {
  const NonCashOverpayment();
}

/// Hay efectivo y los demás pagos ya cubren el total.
class CashNotNeeded extends ApplyPaymentsResult {
  const CashNotNeeded();
}

/// Mensaje en español de un resultado que no permite cobrar; `null` si se
/// puede.
String? applyPaymentsMessage(ApplyPaymentsResult result) => switch (result) {
  PaymentsApplied() => null,
  InsufficientPayment(:final missing) =>
    'Faltan \$${missing.toStringAsFixed(2)}',
  NonCashOverpayment() =>
    'Tarjeta y transferencia no pueden pasar del total; solo el efectivo da '
        'cambio',
  CashNotNeeded() => 'Los otros pagos ya cubren el total; quita el efectivo',
};

/// Reglas de cobro contra el total (design §9.1), con la forma ya validada.
ApplyPaymentsResult applyPayments(Decimal total, List<PaymentInput> payments) {
  PaymentInput? cash;
  var nonCash = Decimal.zero;
  for (final p in payments) {
    if (p.method == PaymentMethod.cash) {
      cash ??= p;
    } else {
      nonCash += p.amount;
    }
  }
  final sum = nonCash + (cash?.amount ?? Decimal.zero);
  if (sum < total) return InsufficientPayment(total - sum);
  if (nonCash > total) return const NonCashOverpayment();
  if (cash != null && nonCash == total) return const CashNotNeeded();
  final change = sum - total;
  return PaymentsApplied(
    change: change,
    cashReceived: cash?.amount ?? Decimal.zero,
    lines: [
      for (final (index, p) in payments.indexed)
        AppliedPayment(
          line: index + 1,
          method: p.method,
          amount: p.method == PaymentMethod.cash ? p.amount - change : p.amount,
          tendered: p.amount,
          change: p.method == PaymentMethod.cash ? change : Decimal.zero,
        ),
    ],
  );
}

const List<int> _quickCashSteps = [10, 50, 100, 200, 500, 1000];

/// Montos rápidos de efectivo para el faltante [remaining] (RF-76), además de
/// "Exacto": `ceil(R/m)·m` con `m` en 10, 50, 100, 200, 500 y 1000, sin
/// repetidos ni iguales a `R`, los 4 menores. 252.40 → 260, 300, 400, 500.
/// Vacío si no falta nada.
List<Decimal> quickCashAmounts(Decimal remaining) {
  if (remaining <= Decimal.zero) return const [];
  final cents = remaining.shift(2).ceil().toBigInt();
  final amounts = <BigInt>{};
  for (final step in _quickCashSteps) {
    final m = BigInt.from(step * 100);
    final rounded = ((cents + m - BigInt.one) ~/ m) * m;
    if (rounded != cents) amounts.add(rounded);
  }
  final sorted = amounts.toList()..sort();
  return [for (final a in sorted.take(4)) Decimal.fromBigInt(a).shift(-2)];
}
