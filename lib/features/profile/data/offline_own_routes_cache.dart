import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:tourism_mobile/features/routes/domain/route.dart';

/// Last-known "Мои маршруты" list, cached so the own-profile screen has
/// something to show offline. Same versioned-JSON convention as
/// SharedPreferencesOfflineRouteStore.
abstract interface class OfflineOwnRoutesCache {
  Future<List<RouteSummary>?> read(String ownerId);

  Future<void> save(String ownerId, List<RouteSummary> routes);

  Future<void> clear();
}

final class SharedPreferencesOfflineOwnRoutesCache
    implements OfflineOwnRoutesCache {
  SharedPreferencesOfflineOwnRoutesCache({
    Future<SharedPreferences> Function()? loader,
    this.accountId = 'legacy',
  }) : _loader = loader ?? SharedPreferences.getInstance;

  final String accountId;
  String get _key => 'crimeatrip.profile.own_routes_cache.$accountId';
  static const _version = 2;

  final Future<SharedPreferences> Function() _loader;
  Future<SharedPreferences>? _prefsFuture;

  Future<SharedPreferences> get _prefs async => _prefsFuture ??= _loader();

  @override
  Future<List<RouteSummary>?> read(String ownerId) async {
    final prefs = await _prefs;
    final raw = prefs.getString(_key);
    if (raw == null) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> ||
          decoded['version'] != _version ||
          decoded['owner_id'] != ownerId) {
        return null;
      }
      final items = decoded['items'];
      if (items is! List) {
        return null;
      }
      return items
          .whereType<Map<String, dynamic>>()
          .map(RouteSummary.fromJson)
          .toList();
    } on Object {
      return null;
    }
  }

  @override
  Future<void> save(String ownerId, List<RouteSummary> routes) async {
    final prefs = await _prefs;
    await prefs.setString(
      _key,
      jsonEncode({
        'version': _version,
        'owner_id': ownerId,
        'items': routes.map((route) => route.toJson()).toList(),
      }),
    );
  }

  @override
  Future<void> clear() async {
    final prefs = await _prefs;
    await prefs.remove(_key);
  }
}

final class MemoryOfflineOwnRoutesCache implements OfflineOwnRoutesCache {
  List<RouteSummary>? _routes;
  String? _ownerId;

  @override
  Future<List<RouteSummary>?> read(String ownerId) async =>
      _ownerId == ownerId ? _routes : null;

  @override
  Future<void> save(String ownerId, List<RouteSummary> routes) async {
    _ownerId = ownerId;
    _routes = routes;
  }

  @override
  Future<void> clear() async {
    _ownerId = null;
    _routes = null;
  }
}
