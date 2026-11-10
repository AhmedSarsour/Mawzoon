import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/manager_suite/domain/admin_input.dart';

void main() {
  group('parseShekels', () {
    test('whole and decimal amounts become agorot', () {
      expect(parseShekels('10'), const Money(1000));
      expect(parseShekels('10.5'), const Money(1050));
      expect(parseShekels('10.05'), const Money(1005));
      expect(parseShekels(' 516 '), const Money(51600));
    });
    test('rejects anything else', () {
      for (final String bad in <String>[
        '',
        '-1',
        '1.234',
        'abc',
        '1,5',
        '١٢',
      ]) {
        expect(parseShekels(bad), isNull, reason: bad);
      }
    });
  });

  test('parseCount stays inside its limit', () {
    expect(parseCount('48'), 48);
    expect(parseCount('336', max: 336), 336);
    expect(parseCount('337', max: 336), isNull);
    expect(parseCount('-1'), isNull);
    expect(parseCount(''), isNull);
  });

  test('percent becomes basis points, 0 to 100 only', () {
    expect(parsePercentBasisPoints('20'), 2000);
    expect(parsePercentBasisPoints('12.5'), 1250);
    expect(parsePercentBasisPoints('100'), 10000);
    expect(parsePercentBasisPoints('100.01'), isNull);
    expect(parsePercentBasisPoints('abc'), isNull);
  });
}
