import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tourism_mobile/core/network/connectivity_provider.dart';

const catalogReadCacheTtl = Duration(minutes: 30);
const personalReadCacheTtl = Duration(minutes: 10);

/// Expire a successful snapshot even when its tab stays mounted. Invalidating
/// an unobserved provider drops the snapshot without fetching it in background.
void expirePersonalSnapshot(Ref ref) {
  Timer? timer;
  void checkExpiry() {
    if (ref.read(isOnlineProvider)) {
      ref.invalidateSelf();
    } else {
      timer = Timer(const Duration(minutes: 1), checkExpiry);
    }
  }

  timer = Timer(personalReadCacheTtl, checkExpiry);
  ref.onDispose(() => timer?.cancel());
}

class _CacheEntry<V> {
  _CacheEntry(this.value, this.expiresAt);
  final V value;
  final DateTime expiresAt;

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

/// Generic in-memory TTL cache.
///
/// Keys must implement [==] and [hashCode] (String, record tuples, etc.).
class ApiCache<K, V> {
  ApiCache({this.ttl = const Duration(minutes: 5)});

  final Duration ttl;
  final _entries = <K, _CacheEntry<V>>{};
  int _generation = 0;

  V? get(K key) {
    final entry = _entries[key];
    if (entry == null) return null;
    if (entry.isExpired) {
      _entries.remove(key);
      return null;
    }
    return entry.value;
  }

  void set(K key, V value) {
    _entries[key] = _CacheEntry(value, DateTime.now().add(ttl));
  }

  /// Loads from the source on a miss. An invalidated in-flight load may still
  /// finish for its original caller, but it cannot restore a cleared entry.
  Future<V> getOrLoad(
    K key,
    Future<V> Function() load, {
    bool Function(V value)? shouldCache,
  }) async {
    final cached = get(key);
    if (cached != null) return cached;
    final generation = _generation;
    final value = await load();
    if (generation == _generation && (shouldCache?.call(value) ?? true)) {
      set(key, value);
    }
    return value;
  }

  void invalidate([K? key]) {
    _generation++;
    if (key != null) {
      _entries.remove(key);
    } else {
      _entries.clear();
    }
  }

  int get length => _entries.length;
}

/// Holds references to all API caches so they can be cleared globally.
class ApiCacheRegistry {
  final _caches = <ApiCache<dynamic, dynamic>>[];

  void register(ApiCache<dynamic, dynamic> cache) {
    _caches.add(cache);
  }

  void unregister(ApiCache<dynamic, dynamic> cache) {
    cache.invalidate();
    _caches.remove(cache);
  }

  void invalidateAll() {
    for (final cache in _caches) {
      cache.invalidate();
    }
  }
}

final apiCacheRegistryProvider = Provider<ApiCacheRegistry>((ref) {
  return ApiCacheRegistry();
});
