import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip/app/app_theme.dart';
import 'package:trip/features/collections/presentation/collections_controller.dart';
import 'package:trip/features/live_location/data/address_search_repository_impl.dart';
import 'package:trip/features/live_location/data/live_location_repository_impl.dart';
import 'package:trip/features/live_location/data/position_source.dart';
import 'package:trip/features/live_location/domain/address_search.dart';
import 'package:trip/features/live_location/presentation/address_search_controller.dart';
import 'package:trip/features/live_location/presentation/live_location_screen.dart';
import 'package:trip/features/live_location/presentation/live_map.dart';
import 'package:trip/features/trips/data/trips_repository_impl.dart';
import 'package:trip/l10n/gen/app_localizations.dart';

import '../../support/fake_http_adapter.dart';
import '../../support/fake_live_location.dart';
import '../../support/fake_trips_repository.dart';
import '../../support/test_app.dart';

/// Waits a little longer than the typing pause.
Future<void> _pause() =>
    Future<void>.delayed(addressDebounce + const Duration(milliseconds: 60));

Future<void> _settle() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Widget _fakeMap(BuildContext context, LiveMapData data) => Column(
  key: const Key('fake-live-map'),
  children: [
    Text('flag:${data.meetup?.id ?? '-'}'),
    Text(
      'pick:${data.pickedPoint == null ? '-' : '${data.pickedPoint!.lat},${data.pickedPoint!.lng}'}',
    ),
    Text('focus:${data.focus == null ? '-' : 'set'}'),
  ],
);

void main() {
  group('text helpers', () {
    test('cleaning squeezes spaces and drops control characters', () {
      expect(
        cleanAddressQuery('  54\t Nguyễn   Lương\nBằng '),
        '54 Nguyễn Lương Bằng',
      );
      expect(cleanAddressQuery('   '), isEmpty);
    });

    test('three characters that are not spaces are needed to search', () {
      expect(isSearchable(''), isFalse);
      expect(isSearchable('ab'), isFalse);
      expect(isSearchable('  a   b  '), isFalse);
      expect(isSearchable('abc'), isTrue);
      expect(isSearchable('54 a'), isTrue);
      expect(isSearchable('x' * 121), isFalse);
    });

    test('the flag takes its name from the address, within the limit', () {
      expect(
        flagLabelFrom('  54 Đường Nguyễn Lương Bằng '),
        '54 Đường Nguyễn Lương Bằng',
      );
      final long = flagLabelFrom('Địa chỉ rất dài ' * 10);
      expect(long.length, lessThanOrEqualTo(maxFlagLabel));
      expect(long.endsWith(' '), isFalse);
    });
  });

  group('repository', () {
    late FakeHttpAdapter adapter;
    late AddressSearchRepositoryImpl repo;
    late (int, Object?) Function(RequestOptions o) answer;

    setUp(() {
      answer = (_) => (200, {'success': true, 'data': <Object?>[]});
      adapter = FakeHttpAdapter((o) => answer(o));
      repo = AddressSearchRepositoryImpl(dioWith(adapter));
    });

    test('asks for suggestions with the cleaned text and the point', () async {
      answer = (_) => (
        200,
        {
          'success': true,
          'data': [
            {
              'placeId': '1:a',
              'title': '54 Đường Nguyễn Lương Bằng',
              'address': '54 Đường Nguyễn Lương Bằng, Đà Nẵng',
            },
            {'placeId': 'no-address'},
            {'address': 'no id'},
            'junk',
          ],
        },
      );
      final result = await repo.suggest(
        '  54   Nguyễn Lương Bằng ',
        near: (lat: 16.07, lng: 108.22),
      );

      final request = adapter.requests.single;
      expect(request.path, '/api/places/address/suggestions');
      expect(request.queryParameters['q'], '54 Nguyễn Lương Bằng');
      expect(request.queryParameters['lat'], 16.07);
      expect(request.queryParameters['lng'], 108.22);
      expect(result, hasLength(1));
      expect(result.single.placeId, '1:a');
    });

    test('leaves the point out when there is none', () async {
      await repo.suggest('chợ hàn');
      expect(
        adapter.requests.single.queryParameters.containsKey('lat'),
        isFalse,
      );
    });

    test('resolves a suggestion to exact coordinates', () async {
      answer = (_) => (
        200,
        {
          'success': true,
          'data': {
            'placeId': '1:a',
            'title': '54 Đường Nguyễn Lương Bằng',
            'address': '54 Đường Nguyễn Lương Bằng, Đà Nẵng',
            'lat': 16.07358,
            'lng': 108.15013,
          },
        },
      );
      final address = await repo.resolve('1:a');
      expect(adapter.requests.single.path, '/api/places/address/resolve');
      expect(adapter.requests.single.queryParameters['placeId'], '1:a');
      expect(address.lat, 16.07358);
      expect(address.lng, 108.15013);
    });

    test('an unusable or out-of-range answer is a failure', () async {
      for (final data in <Object?>[
        null,
        {'placeId': '1:a', 'address': 'x', 'lat': 999, 'lng': 108},
        {'placeId': '1:a', 'address': 'x'},
      ]) {
        answer = (_) => (200, {'success': true, 'data': data});
        await expectLater(repo.resolve('1:a'), throwsA(anything));
      }
    });
  });

  group('controller', () {
    late FakeAddressSearchRepository fake;
    late ProviderContainer container;

    AddressSearchState current() =>
        container.read(addressSearchControllerProvider);
    AddressSearchController controller() =>
        container.read(addressSearchControllerProvider.notifier);

    setUp(() {
      fake = FakeAddressSearchRepository();
      container = ProviderContainer(
        overrides: [addressSearchRepositoryProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);
      container.listen(addressSearchControllerProvider, (_, _) {});
    });

    test('asks nothing for too little text', () async {
      controller().onChanged('');
      expect(current().status, AddressStatus.idle);
      controller().onChanged('ab');
      expect(current().status, AddressStatus.tooShort);
      await _pause();
      expect(fake.queries, isEmpty);
    });

    test('asks once after typing pauses, not once per key', () async {
      controller().onChanged('ngu');
      controller().onChanged('nguyễn');
      controller().onChanged('nguyễn lương');
      expect(current().status, AddressStatus.loading);
      await _pause();
      expect(fake.queries, ['nguyễn lương']);
      expect(current().status, AddressStatus.ready);
      expect(current().results, hasLength(2));
    });

    test(
      'an empty answer and a failure are told apart, and a failure is plain',
      () async {
        fake.suggestions = const [];
        controller().onChanged('zzzzzz');
        await _pause();
        expect(current().status, AddressStatus.empty);

        fake.suggestError = StateError('503 MAPVINA_UNAVAILABLE secret');
        controller().onChanged('zzzzzzz');
        await _pause();
        expect(current().status, AddressStatus.failed);
        expect(current().results, isEmpty);
      },
    );

    test('a late answer to older text is dropped', () async {
      fake.suggestGate = Completer<void>();
      controller().onChanged('nguyễn lương');
      await _pause();
      expect(fake.queries, ['nguyễn lương']);

      fake.suggestions = const [
        AddressSuggestion(
          placeId: '1:new',
          title: 'New',
          address: 'New, Đà Nẵng',
        ),
      ];
      // The user kept typing; the first search is still waiting.
      controller().onChanged('nguyễn lương bằng');
      fake.suggestGate!.complete();
      await _settle();
      await _pause();

      expect(current().results.map((r) => r.placeId), ['1:new']);
    });

    test('choosing looks up the exact point and clears the list', () async {
      controller().onChanged('nguyễn lương bằng');
      await _pause();
      final address = await controller().choose(current().results.first);
      expect(address?.lat, 16.07358);
      expect(fake.resolved, ['1:a']);
      expect(current().status, AddressStatus.idle);
      expect(current().results, isEmpty);
    });

    test('a failed lookup says so without leaving a half state', () async {
      controller().onChanged('nguyễn lương bằng');
      await _pause();
      fake.resolveError = StateError('boom');
      final address = await controller().choose(current().results.first);
      expect(address, isNull);
      expect(current().resolveFailed, isTrue);
      expect(current().resolving, isFalse);
      expect(current().results, isNotEmpty);
    });

    test(
      'clearing forgets everything and ignores answers still on the way',
      () async {
        fake.suggestGate = Completer<void>();
        controller().onChanged('nguyễn lương');
        await _pause();
        controller().clear();
        fake.suggestGate!.complete();
        await _settle();
        expect(current().status, AddressStatus.idle);
        expect(current().results, isEmpty);
      },
    );
  });

  group('screen', () {
    useTallScreen();

    late FakeLiveLocationRepository repo;
    late FakeAddressSearchRepository addresses;

    Future<void> pump(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      repo = FakeLiveLocationRepository(
        liveSnapshot(members: [liveMember('u1')], sharing: true),
      );
      addresses = FakeAddressSearchRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            liveLocationRepositoryProvider.overrideWithValue(repo),
            addressSearchRepositoryProvider.overrideWithValue(addresses),
            positionSourceProvider.overrideWithValue(FakePositionSource()),
            tripsRepositoryProvider.overrideWithValue(FakeTripsRepository()),
            signedInUserIdProvider.overrideWithValue('u1'),
            liveMapBuilderProvider.overrideWithValue(_fakeMap),
          ],
          child: MaterialApp(
            theme: buildTripSenseTheme(),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: const [Locale('en')],
            locale: const Locale('en'),
            home: const LiveLocationScreen(tripId: 't1', tripName: 'Da Nang'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const Key('live-plant-flag')));
      await tester.pump();
    }

    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(find.byKey(const Key('live-address-field')), text);
      await tester.pump();
      await tester.pump(addressDebounce + const Duration(milliseconds: 50));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('the flag form starts with a search box', (tester) async {
      await pump(tester);
      expect(find.byKey(const Key('live-address-field')), findsOneWidget);
      expect(find.text('Find an address'), findsOneWidget);
    });

    testWidgets('asks for three characters first', (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(const Key('live-address-field')), 'ab');
      await tester.pump();
      expect(find.text('Type at least 3 characters.'), findsOneWidget);
      expect(addresses.queries, isEmpty);
    });

    testWidgets(
      'choosing an address puts the flag there, names it and can be sent',
      (tester) async {
        await pump(tester);
        await type(tester, 'nguyễn lương bằng');

        expect(find.byKey(const Key('live-address-results')), findsOneWidget);
        expect(find.text('54 Đường Nguyễn Lương Bằng'), findsOneWidget);

        await tester.tap(find.byKey(const Key('live-address-result-0')));
        await tester.pump();
        await tester.pump();

        expect(addresses.resolved, ['1:a']);
        expect(find.textContaining('pick:16.07358,108.15013'), findsOneWidget);
        expect(find.text('focus:set'), findsOneWidget);
        expect(find.byKey(const Key('live-address-picked')), findsOneWidget);
        expect(find.textContaining('Selected:'), findsOneWidget);
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('live-flag-label')))
              .controller!
              .text,
          '54 Đường Nguyễn Lương Bằng',
        );

        await tester.tap(find.byKey(const Key('live-send-flag')));
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expect(repo.planted.single.lat, 16.07358);
        expect(repo.planted.single.lng, 108.15013);
        expect(repo.planted.single.label, '54 Đường Nguyễn Lương Bằng');
      },
    );

    testWidgets('a name you typed yourself is not replaced', (tester) async {
      await pump(tester);
      await tester.enterText(
        find.byKey(const Key('live-flag-label')),
        'Cổng chính',
      );
      await type(tester, 'nguyễn lương bằng');
      await tester.tap(find.byKey(const Key('live-address-result-1')));
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('live-flag-label')))
            .controller!
            .text,
        'Cổng chính',
      );
    });

    testWidgets('says plainly when nothing matches or the search fails', (
      tester,
    ) async {
      await pump(tester);
      addresses.suggestions = const [];
      await type(tester, 'zzzzzz');
      expect(find.text('No matching address found.'), findsOneWidget);

      addresses.suggestError = StateError('503 MAPVINA_UNAVAILABLE');
      await type(tester, 'zzzzzzz');
      expect(
        find.textContaining('Could not search addresses right now'),
        findsOneWidget,
      );
      expect(find.textContaining('503'), findsNothing);
      expect(find.textContaining('MAPVINA'), findsNothing);
    });

    testWidgets('a failed lookup of the chosen address is explained', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, 'nguyễn lương bằng');
      addresses.resolveError = StateError('boom');
      await tester.tap(find.byKey(const Key('live-address-result-0')));
      await tester.pump();
      await tester.pump();
      expect(
        find.textContaining('Could not get the location of this address'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('live-address-picked')), findsNothing);
    });

    testWidgets('the clear button empties the box', (tester) async {
      await pump(tester);
      await type(tester, 'nguyễn lương bằng');
      await tester.tap(find.byKey(const Key('live-address-clear')));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('live-address-field')))
            .controller!
            .text,
        isEmpty,
      );
      expect(find.byKey(const Key('live-address-results')), findsNothing);
    });
  });
}
