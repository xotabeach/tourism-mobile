import 'package:tourism_mobile/core/cache/api_cache.dart';
import 'package:tourism_mobile/features/routes/domain/route.dart';
import 'package:tourism_mobile/features/routes/domain/routes_repository.dart';

class CachingRoutesRepository implements RoutesRepository {
  CachingRoutesRepository(this._inner, {required ApiCacheRegistry registry})
    : _listCache = ApiCache<String, RouteListPage>(
        ttl: const Duration(minutes: 30),
      ),
      _detailCache = ApiCache<String, RouteDetail>(
        ttl: const Duration(minutes: 30),
      ) {
    registry.register(_listCache);
    registry.register(_detailCache);
  }

  final RoutesRepository _inner;
  final ApiCache<String, RouteListPage> _listCache;
  final ApiCache<String, RouteDetail> _detailCache;

  @override
  Future<RouteListPage> listRoutes({
    String? regionSlug,
    String? placeId,
    String? query,
    int limit = 50,
    int offset = 0,
    RouteCatalogSort sort = RouteCatalogSort.defaultOrder,
  }) async {
    final key =
        '${regionSlug ?? ''}|${placeId ?? ''}|${query ?? ''}|$limit|$offset|${sort.apiValue}';
    return _listCache.getOrLoad(
      key,
      () => _inner.listRoutes(
        regionSlug: regionSlug,
        placeId: placeId,
        query: query,
        limit: limit,
        offset: offset,
        sort: sort,
      ),
    );
  }

  @override
  Future<RouteListPage> listMyRoutes() => _inner.listMyRoutes();

  @override
  Future<RouteDetail> getRoute(String id) =>
      _detailCache.getOrLoad(id, () => _inner.getRoute(id));

  @override
  Future<RouteDetail> getMyRoute(String id) => _inner.getMyRoute(id);
}
