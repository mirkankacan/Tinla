import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/presentation/turkish_case.dart';

void main() {
  test('dotted i becomes İ and dotless ı becomes I', () {
    expect(turkishUpper('Gitar'), 'GİTAR');
    expect(turkishUpper('Bağlama'), 'BAĞLAMA');
    expect(turkishUpper('ışık'), 'IŞIK');
    expect(turkishUpper('Kilitli'), 'KİLİTLİ');
    expect(turkishUpper('Mi'), 'Mİ');
  });
}
