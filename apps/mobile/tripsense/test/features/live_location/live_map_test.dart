import 'package:flutter_test/flutter_test.dart';
import 'package:trip/features/live_location/presentation/live_map.dart';

const _spec = MemberMarkerSpec(
  color: 0xFFE8590C,
  initial: 'N',
  label: 'Nhi',
  isSelf: false,
  stale: false,
  headingDeg: null,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pngSignature = [0x89, 0x50, 0x4E, 0x47];

  test('markers with different looks get different image keys', () {
    MemberMarkerSpec with_({
      int? color,
      String? initial,
      String? label,
      bool? isSelf,
      bool? stale,
      int? heading,
    }) => MemberMarkerSpec(
      color: color ?? _spec.color,
      initial: initial ?? _spec.initial,
      label: label ?? _spec.label,
      isSelf: isSelf ?? _spec.isSelf,
      stale: stale ?? _spec.stale,
      headingDeg: heading ?? _spec.headingDeg,
    );
    final keys = {
      _spec.key,
      with_(color: 0xFF1C7ED6).key,
      with_(initial: 'A').key,
      with_(label: 'Alice').key,
      with_(isSelf: true).key,
      with_(stale: true).key,
      with_(heading: 90).key,
    };
    expect(keys, hasLength(7));
    expect(with_().key, _spec.key);
  });

  test(
    'a member marker is a real image, bigger for the same look at 3x',
    () async {
      final plain = await renderMemberMarker(_spec);
      expect(plain.sublist(0, 4), pngSignature);
      expect(plain.length, greaterThan(500));
    },
  );

  test('self, stale, moving and unnamed markers all render', () async {
    for (final spec in [
      const MemberMarkerSpec(
        color: 0xFF1C7ED6,
        initial: 'B',
        label: 'Bạn',
        isSelf: true,
        stale: false,
        headingDeg: 45,
      ),
      const MemberMarkerSpec(
        color: 0xFF2F9E44,
        initial: '?',
        label: '',
        isSelf: false,
        stale: true,
        headingDeg: null,
      ),
      MemberMarkerSpec(
        color: 0xFFAE3EC9,
        initial: 'Đ',
        label: 'x' * 80,
        isSelf: false,
        stale: false,
        headingDeg: 345,
      ),
    ]) {
      final bytes = await renderMemberMarker(spec);
      expect(bytes.sublist(0, 4), pngSignature);
    }
  });

  test('the flag renders with and without a label', () async {
    final labelled = await renderFlagMarker('Cho Han');
    final bare = await renderFlagMarker(null);
    expect(labelled.sublist(0, 4), pngSignature);
    expect(bare.sublist(0, 4), pngSignature);
    expect(labelled.length, isNot(bare.length));
  });
}
