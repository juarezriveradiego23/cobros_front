import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/suppliers/domain/supplier_rules.dart';

/// Los mismos casos que `cobros_api/src/modules/purchases/domain/rfc.spec.ts`.
void main() {
  group('RFC (RN-36)', () {
    test('persona moral (12) y física (13) válidas', () {
      expect(rfcProblem('DCE010101AB1'), isNull);
      expect(rfcProblem('FMN020202CD2'), isNull);
      expect(rfcProblem('GOMA850315HX7'), isNull);
      expect(rfcProblem('GOMA850315HXA'), isNull);
    });

    test('Ñ y & en las letras', () {
      expect(rfcProblem('Ñ&A010101AB1'), isNull);
      expect(rfcProblem('MUÑO800101AB1'), isNull);
    });

    test('normaliza: recorta y pasa a mayúsculas (la ñ también)', () {
      expect(normalizeRfc('  dce010101ab1 '), 'DCE010101AB1');
      expect(normalizeRfc('muño800101ab1'), 'MUÑO800101AB1');
      expect(rfcProblem(normalizeRfc('  dce010101ab1 ')), isNull);
      // Sin normalizar, las minúsculas no pasan.
      expect(rfcProblem('dce010101ab1'), rfcFormatMessage);
    });

    test('formato: longitud 11 o 14, dígitos en las letras, verificador '
        'inválido', () {
      expect(rfcProblem('DCE010101A1'), rfcFormatMessage);
      expect(rfcProblem('GOMAX850315HX7'), rfcFormatMessage);
      expect(rfcProblem('DC1010101AB1'), rfcFormatMessage);
      expect(rfcProblem('DCE010101ABB'), rfcFormatMessage);
      expect(rfcProblem(''), rfcFormatMessage);
    });

    test('fecha AAMMDD: mes 13, día 0, 31 de abril', () {
      expect(rfcProblem('ABC991332XX1'), rfcDateMessage);
      expect(rfcProblem('ABC990100XX1'), rfcDateMessage);
      expect(rfcProblem('ABC990431XX1'), rfcDateMessage);
      expect(rfcProblem('ABC991231XX1'), isNull);
    });

    test('29 de febrero solo con AA % 4 = 0', () {
      expect(rfcProblem('AAA000229AB1'), isNull);
      expect(rfcProblem('AAAA960229AB1'), isNull);
      expect(rfcProblem('AAA010229AB1'), rfcDateMessage);
      expect(rfcProblem('AAA000230AB1'), rfcDateMessage);
      expect(rfcProblem('AAA010228AB1'), isNull);
    });

    test('mismos mensajes que la API', () {
      expect(
        rfcFormatMessage,
        'El RFC debe tener 12 caracteres (persona moral) o 13 (persona '
        'física) con el formato del SAT',
      );
      expect(
        rfcDateMessage,
        'La fecha del RFC (AAMMDD) no es una fecha válida',
      );
    });
  });

  test('teléfono opcional: 1 a 20 dígitos, espacios, +, paréntesis o '
      'guiones', () {
    expect(phoneProblem(''), isNull);
    expect(phoneProblem('  '), isNull);
    expect(phoneProblem('81 1234 5678'), isNull);
    expect(phoneProblem('+52 (81) 1234-5678'), isNull);
    expect(phoneProblem('81.1234.5678'), phoneRuleMessage);
    expect(phoneProblem('1' * 21), phoneRuleMessage);
    expect(phoneProblem('ext 12'), phoneRuleMessage);
  });

  test('correo opcional', () {
    expect(emailProblem(''), isNull);
    expect(emailProblem(' ventas@mayoristanorte.example '), isNull);
    expect(emailProblem('ventas'), emailRuleMessage);
    expect(emailProblem('ventas@norte'), emailRuleMessage);
    expect(emailProblem('a b@c.mx'), emailRuleMessage);
    expect(emailProblem('${'a' * 250}@c.mx'), isNotNull);
  });
}
