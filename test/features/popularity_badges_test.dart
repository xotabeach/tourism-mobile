import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tourism_mobile/features/places/data/place_view_reporter.dart';
import 'package:tourism_mobile/features/places/domain/place.dart';
import 'package:tourism_mobile/features/places/presentation/widgets/place_hero_card.dart';
import 'package:tourism_mobile/features/routes/domain/route.dart';
import 'package:tourism_mobile/features/routes/presentation/widgets/route_hero_card.dart';
import 'package:tourism_mobile/features/search/presentation/universal_search_panel.dart';

import '../support/test_overrides.dart';

// Spec 19: the server marks popular places and routes and editorial routes
// with a badge, and learns about opened place cards from the app.

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int statusCode = 204;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromBytes(utf8.encode(''), statusCode);
  }

  @override
  void close({bool force = false}) {}
}

/// Exposes completion of each request so retry tests observe the failure
/// before opening the same card again, without relying on wall-clock delays.
class _ControlledDio implements Dio {
  final paths = <String>[];
  late Future<dynamic> attemptFuture;
  late void Function() fail;
  late void Function() succeed;

  @override
  Future<Response<T>> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) {
    paths.add(path);
    final pending = Completer<Response<T>>();
    final requestOptions = RequestOptions(path: path);
    fail = () => pending.completeError(
      DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.badResponse,
        response: Response<void>(
          requestOptions: requestOptions,
          statusCode: 500,
        ),
      ),
    );
    succeed = () => pending.complete(
      Response<T>(requestOptions: requestOptions, statusCode: 204),
    );
    attemptFuture = pending.future;
    return pending.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _routeJson({String? badge, double? rating}) => {
  'id': 'r1',
  'name': 'Тропа',
  'slug': 'tropa',
  'short_description': null,
  'stops_count': 3,
  'transport_mode': 'walk',
  'difficulty': 'moderate',
  'rating_average': ?rating,
  'badge': ?badge,
};

Map<String, dynamic> _placeJson({String? badge}) => {
  'id': 'p1',
  'name': 'Ласточкино гнездо',
  'slug': 'lastochkino-gnezdo',
  'short_description': null,
  'lat': 44.43,
  'lng': 34.13,
  'categories': <dynamic>[],
  'badge': ?badge,
};

void main() {
  group('badge on a route', () {
    test('is separate from the route tags', () {
      final popular = RouteSummary.fromJson(_routeJson(badge: 'popular'));
      final editorial = RouteSummary.fromJson(
        _routeJson(badge: 'editors_choice'),
      );

      expect(routeBadgeLabel(popular.badge), 'Популярное');
      expect(routeBadgeLabel(editorial.badge), 'Выбор редакции');
      expect(routeTagLabels(popular), routeTagLabels(editorial));
      expect(routeTagLabels(popular).first, 'Пешком');
    });

    testWidgets('sits right of the rating and takes its place without one', (
      tester,
    ) async {
      Future<void> pumpCard(double? rating) => tester.pumpWidget(
        ProviderScope(
          overrides: testSessionOverrides(),
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 280,
                  child: RouteHeroCard(
                    route: RouteSummary.fromJson(
                      _routeJson(badge: 'editors_choice', rating: rating),
                    ),
                    height: 220,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final badge = find.text('Выбор редакции');
      final rating = find.byIcon(Icons.star_rounded);
      await pumpCard(4.5);
      final ratedBadge = tester.getCenter(badge);
      final star = tester.getCenter(rating);
      expect(ratedBadge.dx, greaterThan(star.dx));
      expect(ratedBadge.dy, closeTo(star.dy, 1));

      await pumpCard(null);
      expect(rating, findsNothing);
      expect(badge, findsOneWidget);
      expect(tester.getCenter(badge).dx, lessThan(ratedBadge.dx));
      expect(tester.takeException(), isNull);
    });

    test('is absent for no badge and for a value this build does not know', () {
      final plain = RouteSummary.fromJson(_routeJson());
      final unknown = RouteSummary.fromJson(_routeJson(badge: 'trending'));

      expect(routeTagLabels(plain), routeTagLabels(unknown));
      expect(routeTagLabels(plain), isNot(contains('Популярное')));
      expect(routeBadgeLabel('trending'), isNull);
    });

    test('survives the offline cache round trip', () {
      final route = RouteSummary.fromJson(_routeJson(badge: 'popular'));

      expect(RouteSummary.fromJson(route.toJson()).badge, 'popular');
    });
  });

  test('a place carries its badge into the detail model', () {
    final detail = PlaceDetail.fromJson(_placeJson(badge: 'popular'));

    expect(detail.badge, 'popular');
    expect(PlaceSummary.fromJson(_placeJson()).badge, isNull);
  });

  testWidgets('a compact place card shows its popularity badge', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: testSessionOverrides(),
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 280,
                child: PlaceHeroCard(
                  place: PlaceSummary.fromJson(_placeJson(badge: 'popular')),
                  height: 220,
                  interactive: false,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Популярное'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search cards retain their badges with large text', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: testSessionOverrides(),
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 280,
                child: Column(
                  children: [
                    DiscoveryRouteCard(
                      route: RouteSummary.fromJson(
                        _routeJson(badge: 'editors_choice', rating: 4.5),
                      ),
                      onTap: () {},
                    ),
                    DiscoveryPlaceCard(
                      place: PlaceSummary.fromJson(
                        _placeJson(badge: 'popular'),
                      ),
                      onTap: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Выбор редакции'), findsOneWidget);
    expect(find.text('Популярное'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('place view reporter', () {
    late _Adapter adapter;
    late Dio dio;
    var now = DateTime.utc(2026, 10, 8, 10);

    setUp(() {
      adapter = _Adapter();
      dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
        ..httpClientAdapter = adapter;
      now = DateTime.utc(2026, 10, 8, 10);
    });

    test('sends one view per place and day', () async {
      final reporter = PlaceViewReporter(
        dio,
        isEnabled: () => true,
        now: () => now,
      );

      reporter
        ..report('p1')
        ..report('p1')
        ..report('p2');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(adapter.requests.map((request) => request.path), [
        '/api/v1/places/p1/view',
        '/api/v1/places/p2/view',
      ]);
      expect(adapter.requests.first.method, 'POST');

      now = DateTime.utc(2026, 10, 9, 10);
      reporter.report('p1');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(adapter.requests, hasLength(3));
    });

    test('stays silent for a guest', () async {
      PlaceViewReporter(
        dio,
        isEnabled: () => false,
        now: () => now,
      ).report('p1');
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(adapter.requests, isEmpty);
    });

    test('tries again after a failed request', () async {
      final controlled = _ControlledDio();
      final reporter = PlaceViewReporter(
        controlled,
        isEnabled: () => true,
        now: () => now,
      );
      reporter.report('p1');
      // An opening while the first request is in flight is still deduplicated.
      reporter.report('p1');
      expect(controlled.paths, ['/api/v1/places/p1/view']);
      final failure = expectLater(
        controlled.attemptFuture,
        throwsA(isA<DioException>()),
      );
      controlled.fail();
      await failure;

      reporter.report('p1');
      expect(controlled.paths, [
        '/api/v1/places/p1/view',
        '/api/v1/places/p1/view',
      ]);
      controlled.succeed();
      await controlled.attemptFuture;
      reporter.report('p1');
      expect(controlled.paths, hasLength(2));
    });
  });
}
