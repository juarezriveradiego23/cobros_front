/// Vista previa del cálculo de la orden de compra (design de compras §7.1):
/// port exacto de `cobros_api/src/modules/purchases/domain/purchase-calculator.ts`,
/// probado con los mismos casos (`test/fixtures/purchase_cases.json`). La API
/// sigue siendo la fuente de verdad: guarda los importes que calcula ella.
///
/// Aritmética entera y exacta con [BigInt]: costo en diezmilésimas, cantidad
/// en milésimas, importes en centavos, porcentaje en centésimas y tasa en
/// puntos base, con redondeo de la mitad hacia arriba. El IVA se suma sobre
/// la base sin IVA (no aplica `computeBreakdown`). Dart puro.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';

/// Mayor importe de una partida (S y T) y del total de la orden.
final Decimal maxPurchaseAmount = Decimal.parse('9999999.99');
final BigInt _maxPurchaseCents = BigInt.from(999999999);

const String purchaseTotalNotPositive =
    'El total de la orden de compra debe ser mayor que cero';
const String purchaseTotalTooLarge =
    'El total de la orden de compra supera el máximo permitido';
String _lineTooLarge(int line) =>
    'El importe de la partida $line supera el máximo permitido';
String _linePercentInvalid(int line) =>
    'El descuento de la partida $line debe ser mayor que 0 % y a lo sumo '
    '100 %';
String _lineAmountInvalid(int line) =>
    'El descuento de la partida $line debe ser mayor que 0 y no puede '
    'superar su importe';

class PurchaseLineInput {
  const PurchaseLineInput({
    required this.line,
    required this.quantity,
    required this.unitCost,
    required this.taxProfile,
    this.discount,
  });

  /// 1..n en el orden de la captura.
  final int line;

  /// > 0, ya validada contra la precisión de la unidad (a lo sumo 3
  /// decimales).
  final Decimal quantity;

  /// c: costo unitario sin IVA (> 0, a lo sumo 4 decimales).
  final Decimal unitCost;
  final TaxProfile taxProfile;

  /// Porcentaje (0 < p ≤ 100) o monto (> 0), con a lo sumo 2 decimales.
  final DiscountInput? discount;
}

/// Importes de una partida (nombres de las columnas de `purchase_items`).
class PurchaseLineCalc {
  const PurchaseLineCalc({
    required this.line,
    required this.taxProfile,
    required this.taxRate,
    required this.grossAmount,
    required this.discountAmount,
    required this.netAmount,
    required this.taxAmount,
    required this.totalAmount,
    required this.inventoryUnitCost,
  });

  final int line;
  final TaxProfile taxProfile;
  final Decimal taxRate;

  /// S = redondear(q × c, 2).
  final Decimal grossAmount;

  /// D.
  final Decimal discountAmount;

  /// N = S − D.
  final Decimal netAmount;

  /// IVA acreditable = redondear(N × tasa, 2).
  final Decimal taxAmount;

  /// T = N + IVA.
  final Decimal totalAmount;

  /// u: 0 si N = 0; si no, redondear((G − D) / q, 4) (D9).
  final Decimal inventoryUnitCost;
}

class PurchaseTaxCalc {
  const PurchaseTaxCalc({
    required this.taxProfile,
    required this.taxRate,
    required this.base,
    required this.tax,
  });

  final TaxProfile taxProfile;
  final Decimal taxRate;

  /// Σ N de las partidas del perfil.
  final Decimal base;

  /// Σ IVA de las partidas del perfil.
  final Decimal tax;
}

enum PurchaseCalcProblem {
  invalidDiscount('invalid_discount'),
  invalidPurchaseTotal('invalid_purchase_total'),
  purchaseAmountOutOfRange('purchase_amount_out_of_range');

  const PurchaseCalcProblem(this.apiValue);

  /// `errorCode` de la API.
  final String apiValue;
}

sealed class PurchaseCalc {
  const PurchaseCalc();
}

class PurchaseCalcOk extends PurchaseCalc {
  const PurchaseCalcOk({
    required this.lines,
    required this.subtotal,
    required this.discountTotal,
    required this.taxTotal,
    required this.total,
    required this.taxDetails,
  });

  final List<PurchaseLineCalc> lines;
  final Decimal subtotal;
  final Decimal discountTotal;
  final Decimal taxTotal;
  final Decimal total;

  /// Un renglón por perfil presente, en el orden de [TaxProfile.values].
  final List<PurchaseTaxCalc> taxDetails;
}

class PurchaseCalcFailed extends PurchaseCalc {
  const PurchaseCalcFailed(this.problem, this.message, {this.line});

  final PurchaseCalcProblem problem;
  final String message;

  /// Partida del problema; `null` en los del total.
  final int? line;
}

final BigInt _two = BigInt.two;
final BigInt _tenThousand = BigInt.from(10000);
final BigInt _hundredThousand = BigInt.from(100000);

/// `x × 10^places` como entero. Más decimales de los que admite la entrada
/// es un error del llamador.
BigInt scaledInt(Decimal value, int places) {
  final shifted = value.shift(places);
  if (!shifted.isInteger) {
    throw ArgumentError(
      'calculatePurchase: $value tiene más de $places decimales',
    );
  }
  return shifted.toBigInt();
}

/// División entera con redondeo de la mitad hacia arriba (`a ≥ 0`, `b > 0`):
/// ROUND_HALF_UP.
BigInt divHalfUp(BigInt a, BigInt b) => (a * _two + b) ~/ (b * _two);

/// Centavos (≥ 0) → importe con 2 decimales.
Decimal centsToMoney(BigInt cents) => Decimal.fromBigInt(cents).shift(-2);

/// Diezmilésimas (≥ 0) → costo con 4 decimales.
Decimal tenThousandthsToCost(BigInt value) =>
    Decimal.fromBigInt(value).shift(-4);

/// Tasa del perfil en puntos base (1600, 800, 0, 0).
BigInt taxBasisPoints(TaxProfile profile) => scaledInt(profile.rate, 4);

class _Work {
  _Work(this.input, this.sc, this.dc, this.nc, this.ivac, this.tc, this.u4);

  final PurchaseLineInput input;
  final BigInt sc;
  final BigInt dc;
  final BigInt nc;
  final BigInt ivac;
  final BigInt tc;
  final BigInt u4;
}

/// Cálculo de una orden de compra (RN-07 a RN-12, D9).
PurchaseCalc calculatePurchase(List<PurchaseLineInput> lines) {
  final work = <_Work>[];
  for (final input in lines) {
    final q3 = scaledInt(input.quantity, 3);
    final c4 = scaledInt(input.unitCost, 4);
    if (q3 <= BigInt.zero || c4 <= BigInt.zero) {
      throw ArgumentError(
        'calculatePurchase: cantidad y costo deben ser > 0 '
        '(partida ${input.line})',
      );
    }
    final g = q3 * c4;
    final sc = divHalfUp(g, _hundredThousand);
    if (sc > _maxPurchaseCents) {
      return PurchaseCalcFailed(
        PurchaseCalcProblem.purchaseAmountOutOfRange,
        _lineTooLarge(input.line),
        line: input.line,
      );
    }
    var dc = BigInt.zero;
    final discount = input.discount;
    if (discount != null && discount.type == DiscountType.percent) {
      final ph = scaledInt(discount.value, 2);
      if (ph <= BigInt.zero || ph > _tenThousand) {
        return PurchaseCalcFailed(
          PurchaseCalcProblem.invalidDiscount,
          _linePercentInvalid(input.line),
          line: input.line,
        );
      }
      dc = divHalfUp(sc * ph, _tenThousand);
    } else if (discount != null) {
      dc = scaledInt(discount.value, 2);
      if (dc <= BigInt.zero || dc > sc) {
        return PurchaseCalcFailed(
          PurchaseCalcProblem.invalidDiscount,
          _lineAmountInvalid(input.line),
          line: input.line,
        );
      }
    }
    final nc = sc - dc;
    final ivac = divHalfUp(nc * taxBasisPoints(input.taxProfile), _tenThousand);
    final tc = nc + ivac;
    if (tc > _maxPurchaseCents) {
      return PurchaseCalcFailed(
        PurchaseCalcProblem.purchaseAmountOutOfRange,
        _lineTooLarge(input.line),
        line: input.line,
      );
    }
    // D9: con N = 0 (bonificación) u = 0. Con N > 0, G − D ≥ 0.005 (§7.1).
    final num = g - dc * _hundredThousand;
    if (nc > BigInt.zero && num <= BigInt.zero) {
      throw StateError(
        'calculatePurchase: G − D ≤ 0 con neto > 0 (partida ${input.line})',
      );
    }
    final u4 = nc == BigInt.zero ? BigInt.zero : divHalfUp(num, q3);
    work.add(_Work(input, sc, dc, nc, ivac, tc, u4));
  }

  BigInt sum(BigInt Function(_Work l) of, [Iterable<_Work>? from]) =>
      (from ?? work).fold(BigInt.zero, (acc, l) => acc + of(l));

  final totalC = sum((l) => l.tc);
  if (totalC <= BigInt.zero) {
    return const PurchaseCalcFailed(
      PurchaseCalcProblem.invalidPurchaseTotal,
      purchaseTotalNotPositive,
    );
  }
  if (totalC > _maxPurchaseCents) {
    return const PurchaseCalcFailed(
      PurchaseCalcProblem.purchaseAmountOutOfRange,
      purchaseTotalTooLarge,
    );
  }

  return PurchaseCalcOk(
    lines: [
      for (final l in work)
        PurchaseLineCalc(
          line: l.input.line,
          taxProfile: l.input.taxProfile,
          taxRate: l.input.taxProfile.rate,
          grossAmount: centsToMoney(l.sc),
          discountAmount: centsToMoney(l.dc),
          netAmount: centsToMoney(l.nc),
          taxAmount: centsToMoney(l.ivac),
          totalAmount: centsToMoney(l.tc),
          inventoryUnitCost: tenThousandthsToCost(l.u4),
        ),
    ],
    subtotal: centsToMoney(sum((l) => l.sc)),
    discountTotal: centsToMoney(sum((l) => l.dc)),
    taxTotal: centsToMoney(sum((l) => l.ivac)),
    total: centsToMoney(totalC),
    taxDetails: [
      for (final profile in TaxProfile.values)
        if (work.any((l) => l.input.taxProfile == profile))
          PurchaseTaxCalc(
            taxProfile: profile,
            taxRate: profile.rate,
            base: centsToMoney(
              sum(
                (l) => l.nc,
                work.where((l) => l.input.taxProfile == profile),
              ),
            ),
            tax: centsToMoney(
              sum(
                (l) => l.ivac,
                work.where((l) => l.input.taxProfile == profile),
              ),
            ),
          ),
    ],
  );
}
