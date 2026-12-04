import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tourism_mobile/core/cache/api_cache.dart';
import 'package:tourism_mobile/features/home/presentation/all_list_screen.dart';
import 'package:tourism_mobile/features/places/application/places_providers.dart';
import 'package:tourism_mobile/features/places/data/api_places_repository.dart';
import 'package:tourism_mobile/features/places/data/caching_places_repository.dart';
import 'package:tourism_mobile/features/places/data/mock_places_repository.dart';
import 'package:tourism_mobile/features/places/domain/place.dart';
import 'package:tourism_mobile/features/routes/application/routes_providers.dart';
import 'package:tourism_mobile/features/routes/data/api_routes_repository.dart';
import 'package:tourism_mobile/features/routes/data/caching_routes_repository.dart';
import 'package:tourism_mobile/features/routes/domain/route.dart';

import '../../support/test_overrides.dart';

Dio _recordingDio(List<RequestOptions> requests) => Dio()
  ..interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        requests.add(options);
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: options,
            data: {
              'items': <dynamic>[],
              'total': 0,
              'limit': options.queryParameters['limit'],
              'offset': options.queryParameters['offset'],
            },
          ),
        );
      },
    ),
  );

void main() {
  test(
    'home and catalog providers send default to both actual API adapters',
    () async {
      final requests = <RequestOptions>[];
      final dio = _recordingDio(requests);
      addTearDown(dio.close);
      final container = ProviderContainer(
        overrides: [
          routesRepositoryProvider.overrideWithValue(ApiRoutesRepository(dio)),
          placesRepositoryProvider.overrideWithValue(ApiPlacesRepository(dio)),
        ],
      );
      addTearDown(container.dispose);
      await Future.wait([
        container.read(homeRoutesProvider.future),
        container.read(routesListProvider.future),
        container.read(homePlacesProvider.future),
        container.read(placesListProvider.future),
      ]);
      expect(requests, hasLength(4));
      expect(requests.where((r) => r.path == '/api/v1/routes'), hasLength(2));
      expect(requests.where((r) => r.path == '/api/v1/places'), hasLength(2));
      for (final request in requests) {
        expect(request.queryParameters['sort'], 'default');
        expect(request.queryParameters['region_slug'], 'crimea');
      }
    },
  );

  for (final mode in [HomeListMode.routes, HomeListMode.places]) {
    testWidgets(
      '$mode starts recommended, preserves explicit sorts across tabs',
      (tester) async {
        final requests = <RequestOptions>[];
        final dio = _recordingDio(requests);
        addTearDown(dio.close);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...testSessionOverrides(onboardingCompleted: true),
              routesRepositoryProvider.overrideWithValue(
                ApiRoutesRepository(dio),
              ),
              placesRepositoryProvider.overrideWithValue(
                ApiPlacesRepository(dio),
              ),
            ],
            child: MaterialApp(home: AllListScreen(initialMode: mode)),
          ),
        );
        await tester.pumpAndSettle();
        expect(requests.last.queryParameters['sort'], 'default');
        final originalPath = requests.last.path;

        Future<void> choose(String label) async {
          await tester.tap(find.bySemanticsLabel('Сортировка'));
          await tester.pumpAndSettle();
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
        }

        for (final choice in {
          'По популярности': 'popular',
          'Сначала новые': 'date_newest',
          'Сначала старые': 'date_oldest',
          'По названию (А–Я)': 'name_asc',
          'По названию (Я–А)': 'name_desc',
        }.entries) {
          await choose(choice.key);
          expect(requests.last.queryParameters['sort'], choice.value);
          expect(requests.last.queryParameters['offset'], 0);
        }
        final otherTab = mode == HomeListMode.routes ? 'Локации' : 'Маршруты';
        final originalTab = mode == HomeListMode.routes
            ? 'Маршруты'
            : 'Локации';
        await tester.tap(find.text(otherTab).last);
        await tester.pumpAndSettle();
        expect(requests.last.queryParameters['sort'], 'default');
        await choose('По популярности');
        expect(requests.last.queryParameters['sort'], 'popular');
        await tester.tap(find.text(originalTab).last);
        await tester.pumpAndSettle();
        expect(requests.last.path, originalPath);
        expect(requests.last.queryParameters['sort'], 'name_desc');
        // Pull-to-refresh must retain the user's chosen ordering too.
        final refresh = tester.widget<RefreshIndicator>(
          find.byType(RefreshIndicator),
        );
        unawaited(refresh.onRefresh());
        await tester.pumpAndSettle();
        expect(requests.last.queryParameters['sort'], 'name_desc');
        await choose('Рекомендуем');
        expect(requests.last.queryParameters['sort'], 'default');
      },
    );
  }

  test(
    'cache separates editorial and manual orders without losing filters',
    () async {
      final requests = <RequestOptions>[];
      final dio = _recordingDio(requests);
      addTearDown(dio.close);
      final registry = ApiCacheRegistry();
      final routes = CachingRoutesRepository(
        ApiRoutesRepository(dio),
        registry: registry,
      );
      final places = CachingPlacesRepository(
        ApiPlacesRepository(dio),
        registry: registry,
      );
      for (var repeat = 0; repeat < 2; repeat++) {
        for (final sort in [
          RouteCatalogSort.defaultOrder,
          RouteCatalogSort.popular,
          RouteCatalogSort.nameAsc,
        ]) {
          await routes.listRoutes(
            regionSlug: 'crimea',
            placeId: 'cape',
            query: 'море',
            sort: sort,
          );
        }
        for (final sort in [
          PlaceCatalogSort.defaultOrder,
          PlaceCatalogSort.popular,
          PlaceCatalogSort.nameAsc,
        ]) {
          await places.listPlaces(
            regionSlug: 'crimea',
            category: 'nature',
            query: 'море',
            sort: sort,
          );
        }
      }
      expect(requests, hasLength(6));
      for (final path in ['/api/v1/routes', '/api/v1/places']) {
        final scoped = requests.where((r) => r.path == path);
        expect(scoped.map((r) => r.queryParameters['sort']), [
          'default',
          'popular',
          'name_asc',
        ]);
        for (final request in scoped) {
          expect(request.queryParameters['region_slug'], 'crimea');
          expect(request.queryParameters['q'], 'море');
          expect(
            request.queryParameters[path.endsWith('routes')
                ? 'place_id'
                : 'category'],
            path.endsWith('routes') ? 'cape' : 'nature',
          );
        }
      }
    },
  );

  test(
    'mock places keep source order when ranking data is unavailable',
    () async {
      final repository = MockPlacesRepository();
      final initial = await repository.listPlaces();
      final popular = await repository.listPlaces(
        sort: PlaceCatalogSort.popular,
      );
      expect(popular.items.map((p) => p.id), initial.items.map((p) => p.id));
      final named = await repository.listPlaces(sort: PlaceCatalogSort.nameAsc);
      final names = named.items.map((p) => p.name).toList();
      expect(names, [...names]..sort());
    },
  );
}
