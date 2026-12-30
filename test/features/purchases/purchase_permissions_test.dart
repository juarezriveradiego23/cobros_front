import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/purchases/domain/purchase_permissions.dart';

void main() {
  const read = {'inventory.read', 'inventory.read_costs'};

  test('canEditPurchaseDraft exige purchases.create, costos e inventario', () {
    expect(canEditPurchaseDraft({...read, 'purchases.create'}), isTrue);
    expect(
      canEditPurchaseDraft({'purchases.create', 'inventory.read'}),
      isFalse,
    );
    expect(
      canEditPurchaseDraft({'purchases.create', 'inventory.read_costs'}),
      isFalse,
    );
    expect(canEditPurchaseDraft(read), isFalse);
    expect(
      canEditPurchaseDraft({...read, 'purchases.receive_direct'}),
      isFalse,
    );
  });

  test('canReceiveDirect exige purchases.receive_direct, costos e '
      'inventario', () {
    expect(canReceiveDirect({...read, 'purchases.receive_direct'}), isTrue);
    expect(
      canReceiveDirect({'purchases.receive_direct', 'inventory.read'}),
      isFalse,
    );
    expect(
      canReceiveDirect({'purchases.receive_direct', 'inventory.read_costs'}),
      isFalse,
    );
    expect(canReceiveDirect({...read, 'purchases.create'}), isFalse);
    expect(canReceiveDirect(const {}), isFalse);
  });
}
