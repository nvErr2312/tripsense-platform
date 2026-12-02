import 'package:flutter_test/flutter_test.dart';
import 'package:trip/core/network/timing_log_interceptor.dart';

void main() {
  test('masks ids and drops query strings', () {
    expect(
      TimingLogInterceptor.maskPath(
        '/api/trips/3f2b8c1a-1111-2222-3333-444455556666/itinerary?token=abc',
      ),
      '/api/trips/:id/itinerary',
    );
    expect(
      TimingLogInterceptor.maskPath('/api/places/6aba12a310589e2c77061532'),
      '/api/places/:id',
    );
    expect(
      TimingLogInterceptor.maskPath('/api/me/partner-support-cases'),
      '/api/me/partner-support-cases',
    );
  });
}
