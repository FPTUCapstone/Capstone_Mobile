import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/shared/formatters/address_format.dart';

void main() {
  test('BUG-13: drops the postcode and keeps the rest of the address', () {
    expect(
      withoutPostcode('2 Trần Phú, Hải Châu, Đà Nẵng, 550000, Việt Nam'),
      '2 Trần Phú, Hải Châu, Đà Nẵng, Việt Nam',
    );
    expect(withoutPostcode('Đào Tấn, Đà Nẵng, 50500'), 'Đào Tấn, Đà Nẵng');
    expect(withoutPostcode('Đà Nẵng 550000, Việt Nam'), 'Đà Nẵng, Việt Nam');
  });

  test('BUG-13: keeps house numbers and addresses without a postcode', () {
    expect(
      withoutPostcode('12345 Trần Phú, Đà Nẵng'),
      '12345 Trần Phú, Đà Nẵng',
    );
    expect(withoutPostcode('K123/45 Lê Duẩn'), 'K123/45 Lê Duẩn');
    expect(withoutPostcode(''), '');
  });
}
