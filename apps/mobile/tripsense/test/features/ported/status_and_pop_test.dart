import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:trip/features/reservations/presentation/widgets/reservation_widgets.dart';
import 'package:trip/l10n/gen/app_localizations.dart';

void main() {
  test('booking statuses are translated, unknown ones stay readable', () async {
    final vi = await AppLocalizations.delegate.load(const Locale('vi'));
    expect(statusText(vi, 'HELD'), 'Chờ xác nhận');
    expect(statusText(vi, 'CANCELLED'), 'Đã hủy');
    expect(statusText(vi, 'SOMETHING_NEW'), 'something new');
    expect(vi.reservationsCancel, isNot(vi.commonCancel));
  });
}
