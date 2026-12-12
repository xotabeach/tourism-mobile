import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tourism_mobile/core/cache/api_cache.dart';
import 'package:tourism_mobile/core/config/app_config.dart';
import 'package:tourism_mobile/core/errors/app_failure.dart';
import 'package:tourism_mobile/core/network/api_client.dart';
import 'package:tourism_mobile/features/articles/data/api_articles_repository.dart';
import 'package:tourism_mobile/features/articles/data/mock_articles_repository.dart';
import 'package:tourism_mobile/features/articles/domain/article.dart';
import 'package:tourism_mobile/features/articles/domain/articles_repository.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';

final articlesRepositoryProvider = Provider<ArticlesRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.useMockData) {
    return MockArticlesRepository();
  }
  return ApiArticlesRepository(ref.watch(dioProvider));
});

/// Published articles about a route — the "Статьи об этом маршруте" block.
final articlesForRouteProvider = FutureProvider.autoDispose
    .family<ArticleListPage, String>((ref, routeId) {
      return ref
          .watch(articlesRepositoryProvider)
          .listArticles(relatedRouteId: routeId);
    });

/// Published articles about a place.
final articlesForPlaceProvider = FutureProvider.autoDispose
    .family<ArticleListPage, String>((ref, placeId) {
      return ref
          .watch(articlesRepositoryProvider)
          .listArticles(relatedPlaceId: placeId);
    });

/// Published articles by a given author — the profile "Статьи" section.
final articlesByAuthorProvider = FutureProvider.autoDispose
    .family<ArticleListPage, String>((ref, authorUserId) {
      return ref
          .watch(articlesRepositoryProvider)
          .listArticles(authorUserId: authorUserId);
    });

/// "Мои статьи" — every status, own profile only.
final myArticlesProvider = FutureProvider.autoDispose<ArticleListPage>((
  ref,
) async {
  final authenticated = ref.watch(
    sessionProvider.select((s) => s.isAuthenticated),
  );
  if (!authenticated) {
    return const ArticleListPage(items: [], total: 0);
  }
  return ref.watch(articlesRepositoryProvider).listMyArticles();
});

typedef ArticleFeedViewer = ({String? userId, bool isAuthenticated});

final homeArticlesViewerProvider = Provider<ArticleFeedViewer>((ref) {
  return ref.watch(
    sessionProvider.select((session) {
      return (userId: session.userId, isAuthenticated: session.isAuthenticated);
    }),
  );
});

/// Refresh imperative paginated lists as well as Riverpod feeds after deletion.
final articleContentRevisionProvider = StateProvider<int>((ref) {
  ref.watch(homeArticlesViewerProvider);
  return 0;
});

final _homeArticlesCacheProvider = Provider<ApiCache<int, ArticleListPage>>((
  ref,
) {
  // Article summaries can carry viewer-specific data. Renew the cache when
  // switching accounts or repositories, and discard late responses.
  ref.watch(homeArticlesViewerProvider);
  ref.watch(articlesRepositoryProvider);
  final registry = ref.watch(apiCacheRegistryProvider);
  final cache = ApiCache<int, ArticleListPage>(ttl: catalogReadCacheTtl);
  registry.register(cache);
  ref.onDispose(() => registry.unregister(cache));
  return cache;
});

/// Лента свежих опубликованных статей для главной.
final homeArticlesProvider = FutureProvider.autoDispose
    .family<ArticleListPage, ArticleFeedViewer>((ref, viewer) {
      // A still-mounted subscription from the last account must not fetch
      // or receive the current viewer's feed.
      if (ref.watch(homeArticlesViewerProvider) != viewer) {
        return const ArticleListPage(items: [], total: 0);
      }
      const limit = 20;
      final repository = ref.watch(articlesRepositoryProvider);
      return ref
          .watch(_homeArticlesCacheProvider)
          .getOrLoad(limit, () => repository.listArticles(limit: limit));
    });

typedef ArticleDetailKey = ({String articleId, ArticleFeedViewer viewer});

final _articleDetailsCacheProvider = Provider<ApiCache<String, Article>>((ref) {
  ref.watch(homeArticlesViewerProvider);
  ref.watch(articlesRepositoryProvider);
  final registry = ref.watch(apiCacheRegistryProvider);
  final cache = ApiCache<String, Article>(ttl: catalogReadCacheTtl);
  registry.register(cache);
  ref.onDispose(() => registry.unregister(cache));
  return cache;
});

final articleDetailsProvider = FutureProvider.autoDispose
    .family<Article, ArticleDetailKey>((ref, key) {
      // An owner-only article and private reaction flags must never carry
      // over in the previous AsyncValue when the screen changes accounts.
      if (ref.watch(homeArticlesViewerProvider) != key.viewer) {
        throw const NotFoundFailure();
      }
      final repository = ref.watch(articlesRepositoryProvider);
      return ref
          .watch(_articleDetailsCacheProvider)
          .getOrLoad(
            key.articleId,
            () => repository.getArticle(key.articleId),
            shouldCache: (article) => article.status == ArticleStatus.published,
          );
    });

final articleCommentsProvider = FutureProvider.autoDispose
    .family<ArticleCommentPage, ArticleDetailKey>((ref, key) {
      if (ref.watch(homeArticlesViewerProvider) != key.viewer) {
        return const ArticleCommentPage(items: [], total: 0);
      }
      return ref.watch(articlesRepositoryProvider).listComments(key.articleId);
    });

/// Evict only this article. Related lists and comments are reloaded if watched.
void invalidateArticleDetails(
  ProviderContainer container,
  ArticleDetailKey key, {
  bool includeSections = false,
}) {
  if (container.read(homeArticlesViewerProvider) != key.viewer) return;
  container.read(_articleDetailsCacheProvider).invalidate(key.articleId);
  container.invalidate(articleDetailsProvider(key));
  if (includeSections) {
    container.invalidate(articleCommentsProvider(key));
    container.invalidate(articleRelatedProvider(key));
  }
}

/// Saved-for-later articles — the "Статьи" section of the favorites screen.
final savedArticlesProvider = FutureProvider.autoDispose<ArticleListPage>((
  ref,
) async {
  if (!ref.watch(homeArticlesViewerProvider).isAuthenticated) {
    return const ArticleListPage(items: [], total: 0);
  }
  final useMockData = ref.watch(appConfigProvider).useMockData;
  var active = true;
  ref.onDispose(() => active = false);
  final saved = await ref.watch(articlesRepositoryProvider).listSaved();
  if (active && !useMockData) expirePersonalSnapshot(ref);
  return saved;
});

/// "Читайте также" — published articles sharing at least one tag.
final articleRelatedProvider = FutureProvider.autoDispose
    .family<ArticleListPage, ArticleDetailKey>((ref, key) {
      if (ref.watch(homeArticlesViewerProvider) != key.viewer) {
        return const ArticleListPage(items: [], total: 0);
      }
      return ref.watch(articlesRepositoryProvider).listRelated(key.articleId);
    });

/// A deleted article must leave cached home and related feeds immediately.
void invalidateDeletedArticle(ProviderContainer container, Article article) {
  container.read(articleContentRevisionProvider.notifier).state++;
  container.read(_homeArticlesCacheProvider).invalidate();
  container.read(_articleDetailsCacheProvider).invalidate(article.id);
  container.invalidate(homeArticlesProvider);
  container.invalidate(myArticlesProvider);
  container.invalidate(savedArticlesProvider);
  container.invalidate(articlesByAuthorProvider(article.authorUserId));
  container.invalidate(articleRelatedProvider);
  container.invalidate(articleDetailsProvider);
  if (article.relatedRouteId case final routeId?) {
    container.invalidate(articlesForRouteProvider(routeId));
  }
  if (article.relatedPlaceId case final placeId?) {
    container.invalidate(articlesForPlaceProvider(placeId));
  }
}

/// Optimistic like overlay, keyed by article id — `null` means "trust the
/// article's own `likeCount`/`likedByMe`". Deliberately not an
/// `AsyncNotifier` + invalidate-refetch (that's the non-optimistic
/// profile-like pattern): a like should flip the instant it's tapped, and
/// this thin overlay is reverted on failure rather than round-tripping the
/// whole article again.
final articleLikeOverlayProvider = StateProvider.autoDispose
    .family<ArticleLikeStatus?, String>((ref, articleId) {
      ref.watch(homeArticlesViewerProvider);
      return null;
    });

/// The same overlay trick for the bookmark toggle — `null` means "trust the
/// article's own `savedByMe`".
final articleSavedOverlayProvider = StateProvider.autoDispose
    .family<bool?, String>((ref, articleId) {
      ref.watch(homeArticlesViewerProvider);
      return null;
    });
