/// Vista previa del cálculo de la venta (design §3.5): el mismo algoritmo que
/// `cobros_api/src/modules/sales/domain/sale-calculator.ts`, probado con los
/// mismos casos (`test/fixtures/sale_cases.json`). La API sigue siendo la
/// fuente de verdad: la cotización y la confirmación recalculan todo.
///
/// Aritmética entera y exacta con [BigInt]: importes en centavos y
/// porcentajes en centésimas, redondeo de la mitad hacia arriba (importes
/// ≥ 0). Base e IVA salen de [computeBreakdown]. Dart puro.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';

/// Mayor importe de una venta, de su subtotal y de cada pago.
final Decimal maxSaleAmount = Decimal.parse('9999999.99');
final BigInt _maxSaleCents = BigInt.from(999999999);

const String saleAmountTooLarge =
    'El importe de la venta supera el máximo permitido';
const String saleTotalNotPositive =
    'El total de la venta debe ser mayor que cero';
const String _linePercentInvalid =
    'El descuento de la partida debe ser mayor que 0 % y a lo sumo 100 %';
const String _lineAmountInvalid =
    'El descuento de la partida debe ser mayor que 0 y no puede superar su '
    'importe';
const String _globalPercentInvalid =
    'El descuento global debe ser mayor que 0 % y a lo sumo 100 %';
const String _globalAmountInvalid =
    'El descuento global debe ser mayor que 0 y no puede superar la suma de '
    'las partidas';
const String _globalWithoutAmount =
    'No hay importe sobre el cual aplicar el descuento global';

class CalcLineInput {
  const CalcLineInput({
    required this.line,
    required this.unitPrice,
    required this.quantity,
    required this.taxProfile,
    this.discount,
  });

  /// 1..n en el orden del carrito.
  final int line;

  /// Precio con IVA (> 0, 2 decimales).
  final Decimal unitPrice;

  /// Ya validada contra la precisión de la unidad (a lo sumo 3 decimales).
  final Decimal quantity;
  final TaxProfile taxProfile;
  final DiscountInput? discount;
}

class CalcLine {
  const CalcLine({
    required this.line,
    required this.taxProfile,
    required this.taxRate,
    required this.gross,
    required this.lineDiscountAmount,
    required this.net,
    required this.globalShare,
    required this.total,
    required this.base,
    required this.tax,
    required this.exceedsLimit,
    required this.effectivePercent,
  });

  final int line;
  final TaxProfile taxProfile;
  final Decimal taxRate;
  final Decimal gross;
  final Decimal lineDiscountAmount;
  final Decimal net;
  final Decimal globalShare;
  final Decimal total;
  final Decimal base;
  final Decimal tax;

  /// El descuento pedido de la partida rebasa el límite (y guarda algo > 0).
  final bool exceedsLimit;

  /// `round2((lineDiscount + globalShare) × 100 / gross)`; 0 con bruto 0.
  final Decimal effectivePercent;
}

class CalcTaxDetail {
  const CalcTaxDetail({
    required this.taxProfile,
    required this.taxRate,
    required this.base,
    required this.tax,
  });

  final TaxProfile taxProfile;
  final Decimal taxRate;
  final Decimal base;
  final Decimal tax;
}

sealed class CalcResult {
  const CalcResult();
}

class CalcOk extends CalcResult {
  const CalcOk({
    required this.lines,
    required this.subtotal,
    required this.lineDiscountTotal,
    required this.globalDiscountAmount,
    required this.discountTotal,
    required this.taxTotal,
    required this.total,
    required this.taxDetails,
    required this.maxDiscountPercent,
    required this.requiresAuthorization,
  });

  final List<CalcLine> lines;
  final Decimal subtotal;
  final Decimal lineDiscountTotal;
  final Decimal globalDiscountAmount;
  final Decimal discountTotal;
  final Decimal taxTotal;
  final Decimal total;
  final List<CalcTaxDetail> taxDetails;
  final Decimal maxDiscountPercent;

  /// Alguna partida pasa el límite. Implica `discountTotal > 0`. El servidor
  /// decide si el usuario necesita supervisor.
  final bool requiresAuthorization;
}

enum CalcProblem { invalidDiscount, invalidSaleTotal }

class CalcFailed extends CalcResult {
  const CalcFailed(this.problem, this.message, {this.line});

  final CalcProblem problem;
  final String message;

  /// Partida del descuento inválido; `null` en el global y en el total.
  final int? line;
}

final BigInt _ten = BigInt.from(10);
final BigInt _two = BigInt.two;
final BigInt _hundredPercent = BigInt.from(10000);

/// `x × 10^places` como entero. Más decimales de los esperados es un error
/// del llamador.
BigInt _scaled(Decimal value, int places) {
  final shifted = value.shift(places);
  if (!shifted.isInteger) {
    throw ArgumentError('calculateSale: $value tiene más de $places decimales');
  }
  return shifted.toBigInt();
}

/// División entera con redondeo de la mitad hacia arriba (`a ≥ 0`, `b > 0`).
BigInt _divHalfUp(BigInt a, BigInt b) => (a * _two + b) ~/ (b * _two);

/// Centavos → importe con 2 decimales.
Decimal _money(BigInt cents) => Decimal.fromBigInt(cents).shift(-2);

class _Work {
  _Work(this.input, this.gc);

  final CalcLineInput input;
  final BigInt gc;
  BigInt lineDiscountC = BigInt.zero;
  BigInt netC = BigInt.zero;
  BigInt shareC = BigInt.zero;
  BigInt remainder = BigInt.zero;
}

/// Cálculo de una venta con IVA incluido (design §3.1–§3.2).
CalcResult calculateSale({
  required List<CalcLineInput> lines,
  DiscountInput? globalDiscount,
  required Decimal limitPercent,
}) {
  // 1. Brutos y subtotal (se comprueba primero: acota cada bruto).
  final work = [
    for (final line in lines)
      _Work(
        line,
        _divHalfUp(
          _scaled(line.unitPrice, 2) * _scaled(line.quantity, 3),
          _ten.pow(3),
        ),
      ),
  ];
  final subtotalC = work.fold(BigInt.zero, (sum, l) => sum + l.gc);
  if (subtotalC > _maxSaleCents) {
    return const CalcFailed(CalcProblem.invalidSaleTotal, saleAmountTooLarge);
  }

  // 2. Descuento de partida y neto.
  for (final l in work) {
    final discount = l.input.discount;
    if (discount != null && discount.type == DiscountType.percent) {
      final ph = _scaled(discount.value, 2);
      if (ph <= BigInt.zero || ph > _hundredPercent) {
        return CalcFailed(
          CalcProblem.invalidDiscount,
          _linePercentInvalid,
          line: l.input.line,
        );
      }
      l.lineDiscountC = _divHalfUp(l.gc * ph, _hundredPercent);
    } else if (discount != null) {
      final mc = _scaled(discount.value, 2);
      if (mc <= BigInt.zero || mc > l.gc) {
        return CalcFailed(
          CalcProblem.invalidDiscount,
          _lineAmountInvalid,
          line: l.input.line,
        );
      }
      l.lineDiscountC = mc;
    }
    l.netC = l.gc - l.lineDiscountC;
  }

  // 3. Descuento global sobre la suma de netos.
  final sc = work.fold(BigInt.zero, (sum, l) => sum + l.netC);
  var globalC = BigInt.zero;
  if (globalDiscount != null) {
    if (sc == BigInt.zero) {
      return const CalcFailed(
        CalcProblem.invalidDiscount,
        _globalWithoutAmount,
      );
    }
    if (globalDiscount.type == DiscountType.percent) {
      final phG = _scaled(globalDiscount.value, 2);
      if (phG <= BigInt.zero || phG > _hundredPercent) {
        return const CalcFailed(
          CalcProblem.invalidDiscount,
          _globalPercentInvalid,
        );
      }
      globalC = _divHalfUp(sc * phG, _hundredPercent);
    } else {
      final mGc = _scaled(globalDiscount.value, 2);
      if (mGc <= BigInt.zero || mGc > sc) {
        return const CalcFailed(
          CalcProblem.invalidDiscount,
          _globalAmountInvalid,
        );
      }
      globalC = mGc;
    }
  }

  // 4. Prorrateo en centavos: piso y los centavos que faltan, de uno en uno,
  //    por residuo descendente y, en empate, por partida ascendente.
  if (globalC > BigInt.zero) {
    for (final l in work) {
      l.shareC = (globalC * l.netC) ~/ sc;
      l.remainder = (globalC * l.netC) % sc;
    }
    var missing = globalC - work.fold(BigInt.zero, (sum, l) => sum + l.shareC);
    final order = work.where((l) => l.netC > BigInt.zero).toList()
      ..sort(
        (a, b) => a.remainder == b.remainder
            ? a.input.line.compareTo(b.input.line)
            : b.remainder.compareTo(a.remainder),
      );
    for (final l in order) {
      if (missing == BigInt.zero) break;
      l.shareC += BigInt.one;
      missing -= BigInt.one;
    }
  }

  // 5–6. Total, base e IVA por partida; 9. límite con los descuentos pedidos.
  final lh = _scaled(limitPercent, 2);
  final greq = globalDiscount == null
      ? BigInt.zero
      : globalDiscount.type == DiscountType.percent
      ? sc * _scaled(globalDiscount.value, 2)
      : _scaled(globalDiscount.value, 2) * _hundredPercent;
  final calcLines = [
    for (final l in work) _line(l, sc: sc, lh: lh, greq: greq),
  ];

  // 7–8. Totales, desglose y comprobación del total.
  Decimal sum(Iterable<Decimal> values) =>
      values.fold(Decimal.zero, (acc, v) => acc + v);
  final total = sum(calcLines.map((l) => l.total));
  if (total <= Decimal.zero) {
    return const CalcFailed(CalcProblem.invalidSaleTotal, saleTotalNotPositive);
  }
  if (total > maxSaleAmount) {
    return const CalcFailed(CalcProblem.invalidSaleTotal, saleAmountTooLarge);
  }
  final lineDiscountC = work.fold(
    BigInt.zero,
    (acc, l) => acc + l.lineDiscountC,
  );
  final taxDetails = [
    for (final profile in TaxProfile.values)
      if (calcLines.any((l) => l.taxProfile == profile))
        CalcTaxDetail(
          taxProfile: profile,
          taxRate: profile.rate,
          base: sum(
            calcLines.where((l) => l.taxProfile == profile).map((l) => l.base),
          ),
          tax: sum(
            calcLines.where((l) => l.taxProfile == profile).map((l) => l.tax),
          ),
        ),
  ];
  final maxDiscountPercent = calcLines.fold(
    Decimal.zero,
    (max, l) => l.effectivePercent > max ? l.effectivePercent : max,
  );
  return CalcOk(
    lines: calcLines,
    subtotal: _money(subtotalC),
    lineDiscountTotal: _money(lineDiscountC),
    globalDiscountAmount: _money(globalC),
    discountTotal: _money(lineDiscountC + globalC),
    taxTotal: sum(calcLines.map((l) => l.tax)),
    total: total,
    taxDetails: taxDetails,
    maxDiscountPercent: maxDiscountPercent,
    requiresAuthorization: calcLines.any((l) => l.exceedsLimit),
  );
}

CalcLine _line(
  _Work l, {
  required BigInt sc,
  required BigInt lh,
  required BigInt greq,
}) {
  final discount = l.input.discount;
  final lineReq = discount == null
      ? BigInt.zero
      : discount.type == DiscountType.percent
      ? l.gc * _scaled(discount.value, 2)
      : _scaled(discount.value, 2) * _hundredPercent;
  final combinedC = l.lineDiscountC + l.shareC;
  final exceedsLimit =
      combinedC > BigInt.zero &&
      (sc > BigInt.zero
          ? lineReq * sc + greq * l.netC > l.gc * lh * sc
          : lineReq > l.gc * lh);
  final total = _money(l.netC - l.shareC);
  final breakdown = computeBreakdown(total, l.input.taxProfile);
  return CalcLine(
    line: l.input.line,
    taxProfile: l.input.taxProfile,
    taxRate: l.input.taxProfile.rate,
    gross: _money(l.gc),
    lineDiscountAmount: _money(l.lineDiscountC),
    net: _money(l.netC),
    globalShare: _money(l.shareC),
    total: total,
    base: breakdown.base,
    tax: breakdown.tax,
    exceedsLimit: exceedsLimit,
    effectivePercent: l.gc == BigInt.zero
        ? Decimal.zero
        : _money(_divHalfUp(combinedC * _hundredPercent, l.gc)),
  );
}

/// [calculateSale] sobre las partidas de un [Cart] (línea = posición + 1).
CalcResult calculateCart(Cart cart, Decimal limitPercent) => calculateSale(
  lines: [
    for (final (i, line) in cart.lines.indexed)
      CalcLineInput(
        line: i + 1,
        unitPrice: line.unitPrice,
        quantity: line.quantity,
        taxProfile: line.taxProfile,
        discount: line.discount,
      ),
  ],
  globalDiscount: cart.globalDiscount,
  limitPercent: limitPercent,
);
