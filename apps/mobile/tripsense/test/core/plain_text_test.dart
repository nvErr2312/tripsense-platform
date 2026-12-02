import 'package:flutter_test/flutter_test.dart';
import 'package:trip/core/ui/plain_text.dart';

void main() {
  test('plainText strips AI markdown links and bold markers', () {
    expect(
      plainText(
        'Thưởng thức tại **[Mì Quảng Bà Mua](#place:Mì Quảng Bà Mua)**.',
      ),
      'Thưởng thức tại Mì Quảng Bà Mua.',
    );
  });
}
