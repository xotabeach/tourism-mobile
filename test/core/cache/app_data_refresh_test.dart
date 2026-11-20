import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tourism_mobile/core/cache/api_cache.dart';
import 'package:tourism_mobile/core/cache/app_data_refresh.dart';
import 'package:tourism_mobile/features/articles/application/articles_providers.dart';
import 'package:tourism_mobile/features/articles/domain/article.dart';
import 'package:tourism_mobile/features/articles/domain/articles_repository.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';
import 'package:tourism_mobile/features/places/application/places_providers.dart';
import 'package:tourism_mobile/features/places/domain/place.dart';
import 'package:tourism_mobile/features/places/domain/places_repository.dart';
import 'package:tourism_mobile/features/profile/application/profile_providers.dart';
import 'package:tourism_mobile/features/profile/domain/profile.dart';
import 'package:tourism_mobile/features/routes/application/routes_providers.dart';
import 'package:tourism_mobile/features/routes/domain/route.dart';

import '../../support/test_overrides.dart';

class _CountingArticlesRepository implements ArticlesRepository {
  var listCalls = 0;

  @override
  Future<ArticleListPage> listArticles({
    String? relatedRouteId,
    String? relatedPlaceId,
    String? authorUserId,
    String? query,
    ArticleFeedSort sort = ArticleFeedSort.newest,
    int limit = 20,
    int offset = 0,
  }) async {
    listCalls++;
    return const ArticleListPage(items: [], total: 0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingPlacesRepository implements PlacesRepository {
  var listCalls = 0;

  @override
  Future<PlaceListPage> listPlaces({
    String? regionSlug,
    String? category,
    String? query,
    PlaceCatalogSort sort = PlaceCatalogSort.defaultOrder,
    int limit = 50,
    int offset = 0,
  }) async {
    listCalls += 1;
    return const PlaceListPage(items: [], total: 0, limit: 20, offset: 0);
  }

  @override
  Future<PlaceDetail> getPlace(String id) {
    throw UnimplementedError();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('appDataRefreshScopeForTab', () {
    test('maps shell tabs to scopes', () {
      expect(appDataRefreshScopeForTab(0), AppDataRefreshScope.home);
      expect(appDataRefreshScopeForTab(1), AppDataRefreshScope.routesCatalog);
      expect(appDataRefreshScopeForTab(3), AppDataRefreshScope.myRoutes);
      expect(appDataRefreshScopeForTab(4), AppDataRefreshScope.profile);
      expect(appDataRefreshScopeForTab(2), AppDataRefreshScope.all);
    });
  });

  group('refreshAppDataInContainer', () {
    test('clears registered API caches', () async {
      final container = ProviderContainer(
        overrides: testSessionOverrides(onboardingCompleted: true),
      );
      addTearDown(container.dispose);

      final registry = container.read(apiCacheRegistryProvider);
      final cache = ApiCache<String, int>();
      registry.register(cache);
      cache.set('stale', 1);

      await refreshAppDataInContainer(
        container,
        scope: AppDataRefreshScope.home,
      );

      expect(cache.get('stale'), isNull);
    });

    test('profile scope reloads own routes after invalidate', () async {
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          ...testSessionOverrides(onboardingCompleted: true),
          publicProfileProvider.overrideWith((ref, userId) async {
            calls += 1;
            final status = calls == 1 ? 'pending_review' : 'published';
            final base = ref.watch(profileProvider);
            return ProfileSnapshot(
              displayName: base.displayName,
              rank: base.rank,
              coverImageAsset: base.coverImageAsset,
              avatarImageUrl: base.avatarImageUrl,
              coverImageUrl: base.coverImageUrl,
              achievementPages: base.achievementPages,
              publishedRoutes: [
                RouteSummary(
                  id: 'route-1',
                  name: 'Тестовый маршрут',
                  slug: 'test-route',
                  shortDescription: 'desc',
                  stopsCount: 1,
                  ownerUserId: userId,
                  publicationStatus: status,
                  source: 'user_created',
                ),
              ],
            );
          }),
        ],
      );
      addTearDown(container.dispose);

      final first = await container.read(
        publicProfileProvider('mock-user').future,
      );
      expect(first.publishedRoutes.single.publicationStatus, 'pending_review');

      await refreshAppDataInContainer(
        container,
        scope: AppDataRefreshScope.profile,
        profileUserId: 'mock-user',
      );

      final second = await container.read(
        publicProfileProvider('mock-user').future,
      );
      expect(second.publishedRoutes.single.publicationStatus, 'published');
      expect(calls, greaterThanOrEqualTo(2));
    });

    test('home scope refreshes home routes future', () async {
      final container = ProviderContainer(
        overrides: testSessionOverrides(onboardingCompleted: true),
      );
      addTearDown(container.dispose);

      final before = await container.read(homeRoutesProvider.future);
      expect(before.items, isNotEmpty);

      await refreshAppDataInContainer(
        container,
        scope: AppDataRefreshScope.home,
      );

      final after = await container.read(homeRoutesProvider.future);
      expect(after.items, isNotEmpty);
    });

    test('home articles reload on refresh and after sign-out', () async {
      final repository = _CountingArticlesRepository();
      final container = ProviderContainer(
        overrides: [
          ...testSessionOverrides(onboardingCompleted: true),
          articlesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final viewer = container.read(homeArticlesViewerProvider);
      final feedProvider = homeArticlesProvider(viewer);
      final feed = container.listen(feedProvider.future, (_, _) {});
      await feed.read();
      expect(repository.listCalls, 1);

      container.invalidate(feedProvider);
      await feed.read();
      expect(repository.listCalls, 1);

      await refreshAppDataInContainer(
        container,
        scope: AppDataRefreshScope.home,
      );
      expect(repository.listCalls, 2);

      await container.read(sessionProvider.notifier).clearSession();
      final signedOut = homeArticlesProvider(
        container.read(homeArticlesViewerProvider),
      );
      final guestFeed = container.listen(signedOut, (_, _) {});
      expect(guestFeed.read().hasValue, isFalse);
      await container.read(signedOut.future);
      expect(repository.listCalls, 3);
      await feed.read();
      expect(repository.listCalls, 3);
    });

    test('mounted article reactions reset when the viewer signs out', () async {
      final container = ProviderContainer(
        overrides: testSessionOverrides(onboardingCompleted: true),
      );
      addTearDown(container.dispose);
      final like = articleLikeOverlayProvider('article-1');
      final bookmark = articleSavedOverlayProvider('article-1');
      final likeSubscription = container.listen(like, (_, _) {});
      final bookmarkSubscription = container.listen(bookmark, (_, _) {});
      final oldLike = container.read(like.notifier);
      oldLike.state = const ArticleLikeStatus(likeCount: 1, likedByMe: true);
      container.read(bookmark.notifier).state = true;

      await container.read(sessionProvider.notifier).clearSession();

      expect(likeSubscription.read(), isNull);
      expect(bookmarkSubscription.read(), isNull);
      expect(oldLike.mounted, isFalse);
    });

    test('my routes refresh reloads its saved articles section', () async {
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          ...testSessionOverrides(onboardingCompleted: true),
          savedArticlesProvider.overrideWith((ref) async {
            calls++;
            return ArticleListPage(items: const [], total: calls);
          }),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        savedArticlesProvider.future,
        (_, _) {},
      );
      addTearDown(subscription.close);
      expect((await subscription.read()).total, 1);

      await refreshAppDataInContainer(
        container,
        scope: AppDataRefreshScope.myRoutes,
      );

      expect((await subscription.read()).total, 2);
    });

    test('home and myRoutes scopes refetch places', () async {
      final repo = _CountingPlacesRepository();
      final container = ProviderContainer(
        overrides: [
          ...testSessionOverrides(onboardingCompleted: true),
          placesRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(homePlacesProvider.future);
      expect(repo.listCalls, 1);

      await refreshAppDataInContainer(
        container,
        scope: AppDataRefreshScope.home,
      );
      expect(repo.listCalls, 2);

      await refreshAppDataInContainer(
        container,
        scope: AppDataRefreshScope.myRoutes,
      );
      expect(repo.listCalls, 3);
    });
  });
}
