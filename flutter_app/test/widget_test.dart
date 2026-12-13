import 'package:flutter_test/flutter_test.dart';
import 'package:shuman/models.dart';
import 'package:shuman/theme.dart';

void main() {
  test('money format', () {
    expect(money(1500), '1 500 смн');
    expect(money(20), '20 смн');
  });

  test('zone delivery', () {
    const z = Zone('Душанбе', 20, 500);
    expect(z.deliveryFor(100), 20);
    expect(z.deliveryFor(500), 0);
  });
}
