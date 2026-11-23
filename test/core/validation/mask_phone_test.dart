import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/validation/mask_phone.dart';

void main() {
  group('maskPhone', () {
    test('a full number shows its last two digits and nothing else', () {
      expect(maskPhone('+972541234518'), '…18');
      expect(maskPhone('054-123-4518'), '…18');
    });

    test('the two digits the office server sends pass through', () {
      expect(maskPhone('18'), '…18');
    });

    test('Arabic-Indic digits read as 0-9', () {
      expect(maskPhone('٠٥٤١٢٣٤٥١٨'), '…18');
    });

    test('never shows more than two digits', () {
      expect(maskPhone('+972541234518').contains('4'), isFalse);
      expect(maskPhone('+972541234518').length, 3);
    });

    test('too short or missing shows what there is, or nothing', () {
      expect(maskPhone('5'), '…5');
      expect(maskPhone(''), '');
      expect(maskPhone(null), '');
      expect(maskPhone('abc'), '');
    });
  });
}
