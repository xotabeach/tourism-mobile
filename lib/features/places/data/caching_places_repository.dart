import 'package:tourism_mobile/core/cache/api_cache.dart';
import 'package:tourism_mobile/features/places/domain/place.dart';
import 'package:tourism_mobile/features/places/domain/places_repository.dart';

class CachingPlacesRepository implements PlacesRepository {
  CachingPlacesRepository(this._inner, {required ApiCacheRegistry registry})
    : _listCache = ApiCache<String, PlaceListPage>(
        ttl: const Duration(minutes: 30),
      ),
      _detailCache = ApiCache<String, PlaceDetail>(
        ttl: const Duration(minutes: 30),
      ) {
    registry.register(_listCache);
    registry.register(_detailCache);
  }

  final PlacesRepository _inner;
  final ApiCache<String, PlaceListPage> _listCache;
  final ApiCache<String, PlaceDetail> _detailCache;

  @override
  Future<PlaceListPage> listPlaces({
    String? regionSlug,
    String? category,
    String? query,
    PlaceCatalogSort sort = PlaceCatalogSort.defaultOrder,
    int limit = 50,
    int offset = 0,
  }) async {
    final key =
        '${regionSlug ?? ''}|${category ?? ''}|${query ?? ''}|'
        '${sort.apiValue}|$limit|$offset';
    return _listCache.getOrLoad(
      key,
      () => _inner.listPlaces(
        regionSlug: regionSlug,
        category: category,
        query: query,
        sort: sort,
        limit: limit,
        offset: offset,
      ),
    );
  }

  @override
  Future<PlaceDetail> getPlace(String id) =>
      _detailCache.getOrLoad(id, () => _inner.getPlace(id));
}
