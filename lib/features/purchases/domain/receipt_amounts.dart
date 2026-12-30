/// Importes de una recepción (design de compras §7.4, D8): port de
/// `cobros_api/src/modules/purchases/domain/receipt-amounts.ts` para la vista
/// previa de la pantalla de recepción con costos. Dart puro.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/purchases/domain/purchase_calculator.dart';

/// Lo que la recepción necesita de la partida de la orden.
class ReceiptLineInput {
  const ReceiptLineInput({
    required this.quantity,
    required this.unitCost,
    required this.taxProfile,
    this.discount,
    required this.grossAmount,
    required this.discountAmount,
  });

  /// q pedida.
  final Decimal quantity;

  /// c capturado.
  final Decimal unitCost;
  final TaxProfile taxProfile;
  final DiscountInput? discount;

  /// S de la partida.
  final Decimal grossAmount;

  /// D de la partida.
  final Decimal discountAmount;
}

class ReceiptAmounts {
  const ReceiptAmounts({
    required this.taxProfile,
    required this.taxRate,
    required this.grossAmount,
    required this.discountAmount,
    required this.netAmount,
    required this.taxAmount,
    required this.totalAmount,
  });

  final TaxProfile taxProfile;
  final Decimal taxRate;
  final Decimal grossAmount;
  final Decimal discountAmount;
  final Decimal netAmount;
  final Decimal taxAmount;
  final Decimal totalAmount;
}

final BigInt _tenThousand = BigInt.from(10000);
final BigInt _hundredThousand = BigInt.from(100000);

/// Importes de recibir [received] de una partida que ya tenía
/// [receivedBefore]. Acumulados: `Sᵣ = Sacum(Q1) − Sacum(Q0)` y
/// `Dᵣ = Dacum(Q1) − Dacum(Q0)`, así que cada importe es ≥ 0 y la recepción
/// que completa la partida deja `Σ Sᵣ = S` y `Σ Dᵣ = D`. El IVA es el de la
/// base de la recepción (RN-14). Lanza [ArgumentError] si no se cumple
/// `0 ≤ antes < después ≤ pedida`.
ReceiptAmounts receiptAmounts(
  ReceiptLineInput line,
  Decimal receivedBefore,
  Decimal received,
) {
  final q = scaledInt(line.quantity, 3);
  final c4 = scaledInt(line.unitCost, 4);
  final sc = scaledInt(line.grossAmount, 2);
  final dc = scaledInt(line.discountAmount, 2);
  final q0 = scaledInt(receivedBefore, 3);
  final q1 = q0 + scaledInt(received, 3);
  if (q0 < BigInt.zero || q1 <= q0 || q1 > q) {
    throw ArgumentError(
      'receiptAmounts: cantidades fuera de rango (0 ≤ antes < después ≤ '
      'pedida)',
    );
  }
  BigInt sAcum(BigInt acc) => divHalfUp(acc * c4, _hundredThousand);
  final discount = line.discount;
  BigInt dAcum(BigInt acc) {
    if (discount == null) return BigInt.zero;
    if (discount.type == DiscountType.percent) {
      return divHalfUp(sAcum(acc) * scaledInt(discount.value, 2), _tenThousand);
    }
    // Monto: 0 < D ≤ S, así que S > 0.
    return divHalfUp(dc * sAcum(acc), sc);
  }

  final sr = sAcum(q1) - sAcum(q0);
  final dr = dAcum(q1) - dAcum(q0);
  final nr = sr - dr;
  final ivar = divHalfUp(nr * taxBasisPoints(line.taxProfile), _tenThousand);
  return ReceiptAmounts(
    taxProfile: line.taxProfile,
    taxRate: line.taxProfile.rate,
    grossAmount: centsToMoney(sr),
    discountAmount: centsToMoney(dr),
    netAmount: centsToMoney(nr),
    taxAmount: centsToMoney(ivar),
    totalAmount: centsToMoney(nr + ivar),
  );
}
