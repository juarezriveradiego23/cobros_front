import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';

import '../../helpers/fake_catalog_api.dart';

/// Formulario con los mismos valores que [before].
ProductFormValues _same(
  ProductDetail before, {
  String? name,
  String? description,
  String? categoryId,
  bool noCategory = false,
  String? brandId,
  bool noBrand = false,
  TaxProfile? taxProfile,
  String? satUnitKey,
}) => ProductFormValues(
  name: name ?? before.name,
  description: description ?? before.description ?? '',
  unitId: before.unit.id,
  categoryId: noCategory ? null : categoryId ?? before.category?.id,
  brandId: noBrand ? null : brandId ?? before.brand?.id,
  taxProfile: taxProfile ?? before.taxProfile,
  satProductKey: before.satProductKey ?? '',
  satUnitKey: satUnitKey ?? before.satUnitKey ?? '',
);

void main() {
  final before = sampleProduct();

  group('ProductChanges.diff', () {
    test('sin cambios → isEmpty', () {
      final changes = ProductChanges.diff(
        before,
        _same(before, name: '  ${before.name} '),
        canChangePrices: true,
      );
      expect(changes.isEmpty, isTrue);
      expect(changes.toJson(), isEmpty);
    });

    test('vaciar la descripción → description: null', () {
      final changes = ProductChanges.diff(
        before,
        _same(before, description: '   '),
        canChangePrices: true,
      );
      expect(changes.toJson(), {'description': null});
    });

    test('"Sin marca" → brandId: null', () {
      final changes = ProductChanges.diff(
        before,
        _same(before, noBrand: true),
        canChangePrices: true,
      );
      expect(changes.toJson(), {'brandId': null});
    });

    test('"Sin categoría" → categoryId: null; otra categoría → su id', () {
      expect(
        ProductChanges.diff(
          before,
          _same(before, noCategory: true),
          canChangePrices: true,
        ).toJson(),
        {'categoryId': null},
      );
      expect(
        ProductChanges.diff(
          before,
          _same(before, categoryId: 'cat-2'),
          canChangePrices: true,
        ).toJson(),
        {'categoryId': 'cat-2'},
      );
    });

    test('perfil cambiado sin canChangePrices → sin taxProfile', () {
      final form = _same(before, taxProfile: TaxProfile.iva8);
      expect(
        ProductChanges.diff(before, form, canChangePrices: false).isEmpty,
        isTrue,
      );
      expect(
        ProductChanges.diff(before, form, canChangePrices: true).toJson(),
        {'taxProfile': 'IVA_8'},
      );
    });

    test('clave SAT de unidad se compara en mayúsculas', () {
      expect(
        ProductChanges.diff(
          before,
          _same(before, satUnitKey: 'h87'),
          canChangePrices: true,
        ).isEmpty,
        isTrue,
      );
    });
  });

  group('NewVariant', () {
    test('sin precio no lleva "price"', () {
      const variant = NewVariant(name: 'Rojo', sku: 'CAM-R');
      expect(variant.toJson(), {'name': 'Rojo', 'sku': 'CAM-R'});
      expect(variant.toJson().containsKey('price'), isFalse);
    });

    test('con precio lo manda con 2 decimales', () {
      final variant = NewVariant(
        price: Decimal.parse('25.5'),
        attributes: const [VariantAttribute(name: 'Color', value: 'Rojo')],
        generateBarcode: true,
      );
      expect(variant.toJson(), {
        'attributes': [
          {'name': 'Color', 'value': 'Rojo'},
        ],
        'price': '25.50',
        'generateBarcode': true,
      });
    });
  });

  group('VariantChanges.diff', () {
    final variant = before.variants.single;

    test('sin cambios → isEmpty', () {
      expect(
        VariantChanges.diff(
          variant,
          name: variant.name,
          sku: ' ${variant.sku} ',
          attributes: variant.attributes,
        ).isEmpty,
        isTrue,
      );
    });

    test('solo manda lo que cambió', () {
      expect(
        VariantChanges.diff(
          variant,
          name: variant.name,
          sku: 'REF-601',
          attributes: const [VariantAttribute(name: 'Talla', value: 'M')],
        ).toJson(),
        {
          'sku': 'REF-601',
          'attributes': [
            {'name': 'Talla', 'value': 'M'},
          ],
        },
      );
    });
  });
}
