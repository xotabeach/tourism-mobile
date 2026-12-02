import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tourism_mobile/core/network/api_client.dart';
import 'package:tourism_mobile/core/network/app_version_headers.dart';
import 'package:tourism_mobile/core/storage/memory_secure_storage.dart';
import 'package:tourism_mobile/core/storage/secure_storage_port.dart';
import 'package:tourism_mobile/features/auth/domain/auth_repository.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';
import 'package:tourism_mobile/features/onboarding/data/session_identity_cache.dart';
import 'package:tourism_mobile/features/profile/data/offline_own_routes_cache.dart';
import 'package:tourism_mobile/features/route_execution/application/location_sharing.dart';
import 'package:tourism_mobile/features/settings/application/settings_providers.dart';

import '../support/test_overrides.dart';

class _Auth implements AuthRepository {
  final refreshGate = Completer<AuthTokens>();
  final logoutGate = Completer<void>();
  final patchGate = Completer<MeProfile>();
  int refreshCalls = 0;
  int logoutCalls = 0;
  @override
  Future<AuthTokens> refresh(String refreshToken) {
    refreshCalls++;
    return refreshGate.future;
  }

  @override
  Future<void> logout(String refreshToken) {
    logoutCalls++;
    return logoutGate.future;
  }

  @override
  Future<AuthTokens> verifyOtp({
    required String phone,
    required String code,
    required bool privacyAccepted,
    required bool personalDataAccepted,
  }) async => const AuthTokens(
    accessToken: 'access-B',
    refreshToken: 'refresh-B',
    expiresIn: 900,
  );
  @override
  Future<MeProfile> getMe(String accessToken) async =>
      const MeProfile(id: 'B', displayName: 'B', phone: '+79000000002');
  @override
  Future<MeProfile> patchMe({
    required String accessToken,
    String? displayName,
    bool? notifyPushEnabled,
    bool? notifySmsEnabled,
    bool? notifyHapticsEnabled,
  }) => patchGate.future;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _a = SessionState(
  isHydrated: true,
  onboardingCompleted: true,
  userId: 'A',
  phone: '+79000000001',
  accessToken: 'access-A',
);

Future<
  ({
    SessionController controller,
    MemorySecureStorage storage,
    MemorySessionIdentityCache cache,
  })
>
_create(_Auth auth) async {
  final storage = MemorySecureStorage();
  await storage.write(key: SecureStorageKeys.refreshToken, value: 'refresh-A');
  final cache = MemorySessionIdentityCache();
  await cache.save(const CachedIdentity(userId: 'A', phone: '+79000000001'));
  final controller = SessionController(
    authRepository: auth,
    secureStorage: storage,
    identityCache: cache,
    useMockData: false,
    initial: _a,
  );
  return (controller: controller, storage: storage, cache: cache);
}

Future<void> _loginB(SessionController controller) async {
  controller.saveIdentity(phone: '+79000000002');
  await controller.verifyOtp(
    code: '1234',
    privacyAccepted: true,
    personalDataAccepted: true,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'logout clears identity and storage while remote logout is still pending',
    () async {
      final auth = _Auth();
      final fixture = await _create(auth);
      addTearDown(fixture.controller.dispose);
      await fixture.controller.clearSession().timeout(
        const Duration(milliseconds: 300),
      );
      expect(auth.logoutCalls, 1);
      expect(auth.logoutGate.isCompleted, isFalse);
      expect(fixture.controller.state.userId, isNull);
      expect(
        await fixture.storage.read(key: SecureStorageKeys.refreshToken),
        isNull,
      );
      expect(await fixture.cache.read(), isNull);
      auth.logoutGate.complete();
    },
  );

  test(
    'a new refresh cannot read the departing account during local cleanup',
    () async {
      final auth = _Auth();
      final storage = _DelayedDeleteStorage();
      await storage.write(
        key: SecureStorageKeys.refreshToken,
        value: 'refresh-A',
      );
      final controller = SessionController(
        authRepository: auth,
        secureStorage: storage,
        useMockData: false,
        initial: _a,
      );
      addTearDown(controller.dispose);
      final logout = controller.clearSession();
      await storage.deleting.future;
      try {
        expect(
          await controller.refreshAccessToken().timeout(
            const Duration(milliseconds: 300),
          ),
          isNull,
        );
        expect(auth.refreshCalls, 0);
        expect(controller.state.userId, isNull);
      } finally {
        storage.release.complete();
        auth.logoutGate.complete();
        await logout;
      }
      expect(await storage.read(key: SecureStorageKeys.refreshToken), isNull);
    },
  );

  test(
    'a synchronous sign-out listener cannot capture A token before the barrier',
    () async {
      final auth = _Auth();
      final storage = _ReentrantReadStorage();
      await storage.write(
        key: SecureStorageKeys.refreshToken,
        value: 'refresh-A',
      );
      final controller = SessionController(
        authRepository: auth,
        secureStorage: storage,
        useMockData: false,
        initial: _a,
      );
      addTearDown(controller.dispose);
      Future<String?>? reentrant;
      var observed = false;
      final remove = controller.addListener((session) {
        if (session.userId != null || observed) return;
        observed = true;
        storage.gateRead = true;
        reentrant = controller.refreshAccessToken();
        storage.gateRead = false;
      });
      addTearDown(remove);
      await controller.clearSession();
      auth.logoutGate.complete();
      // Any read captured by the listener would now return A after cleanup.
      storage.release.complete();
      auth.refreshGate.complete(
        const AuthTokens(
          accessToken: 'late-A',
          refreshToken: 'late-refresh-A',
          expiresIn: 900,
        ),
      );
      expect(await reentrant, isNull);
      expect(auth.refreshCalls, 0);
      expect(controller.state.userId, isNull);
      expect(await storage.read(key: SecureStorageKeys.refreshToken), isNull);
    },
  );

  test(
    'late refresh cannot resurrect A or overwrite B refresh token',
    () async {
      final auth = _Auth();
      final fixture = await _create(auth);
      addTearDown(fixture.controller.dispose);
      final refresh = fixture.controller.refreshAccessToken();
      await Future<void>.delayed(Duration.zero);
      expect(auth.refreshCalls, 1);
      await fixture.controller.clearSession();
      auth.logoutGate.complete();
      await _loginB(fixture.controller);
      auth.refreshGate.complete(
        const AuthTokens(
          accessToken: 'late-A',
          refreshToken: 'late-refresh-A',
          expiresIn: 900,
        ),
      );
      expect(await refresh, isNull);
      expect(fixture.controller.state.userId, 'B');
      expect(fixture.controller.state.accessToken, 'access-B');
      expect(
        await fixture.storage.read(key: SecureStorageKeys.refreshToken),
        'refresh-B',
      );
    },
  );

  test('late profile mutation from A cannot replace B profile', () async {
    final auth = _Auth();
    final fixture = await _create(auth);
    addTearDown(fixture.controller.dispose);
    final patch = fixture.controller.updateDisplayName('A changed');
    await fixture.controller.clearSession();
    auth.logoutGate.complete();
    await _loginB(fixture.controller);
    auth.patchGate.complete(
      const MeProfile(id: 'A', displayName: 'A changed', phone: '+79000000001'),
    );
    await patch;
    expect(fixture.controller.state.userId, 'B');
    expect(fixture.controller.state.displayName, 'B');
  });

  for (final status in [200, 401]) {
    test(
      'a late HTTP $status from A is discarded and never replayed as B',
      () async {
        final auth = _Auth();
        final fixture = await _create(auth);
        final container = ProviderContainer(
          overrides: [
            ...testSessionOverrides(),
            appVersionHeadersLoaderProvider.overrideWithValue(() async => {}),
            sessionProvider.overrideWith((ref) => fixture.controller),
          ],
        );
        addTearDown(container.dispose);
        final dio = container.read(dioProvider);
        final adapter = _PendingAdapter();
        dio.httpClientAdapter = adapter;
        final request = dio.get<Map<String, dynamic>>('/api/v1/me/private');
        final result = expectLater(request, throwsA(isA<DioException>()));
        await adapter.started.future;
        expect(adapter.authorization, 'Bearer access-A');
        await fixture.controller.clearSession();
        auth.logoutGate.complete();
        await _loginB(fixture.controller);
        adapter.response.complete(
          ResponseBody.fromString(
            '{"private":"A"}',
            status,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );
        await result;
        expect(adapter.calls, 1);
        expect(auth.refreshCalls, 0);
        expect(fixture.controller.state.userId, 'B');
      },
    );
  }

  test(
    'own route caches are isolated by account even if an old write completes',
    () async {
      final a = SharedPreferencesOfflineOwnRoutesCache(accountId: 'A');
      final b = SharedPreferencesOfflineOwnRoutesCache(accountId: 'B');
      await a.save('A', []);
      expect(await a.read('A'), isNotNull);
      expect(await b.read('B'), isNull);
      await b.save('B', []);
      await a.clear();
      expect(await b.read('B'), isNotNull);
    },
  );

  test('settings and location preferences do not carry from A to B', () async {
    final auth = _Auth();
    final fixture = await _create(auth);
    final container = ProviderContainer(
      overrides: [
        ...testSessionOverrides(),
        sessionProvider.overrideWith((ref) => fixture.controller),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(settingsPreferencesProvider.notifier)
        .setPaymentLast4('9999');
    final locationA = container.read(locationSharingProvider.notifier);
    await locationA.setShareEnabled(false);
    await locationA.markAsked();
    await fixture.controller.clearSession();
    auth.logoutGate.complete();
    await _loginB(fixture.controller);
    final locationB = container.read(locationSharingProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(settingsPreferencesProvider).paymentLast4, '1234');
    expect(locationB.state.asked, isFalse);
    expect(locationB.state.shareEnabled, isTrue);
  });

  test('a location toggle is not overwritten by pending restoration', () async {
    SharedPreferences.setMockInitialValues({
      'settings.share_position_with_marks.A': true,
    });
    final controller = LocationSharingController(accountId: 'A');
    addTearDown(controller.dispose);
    await controller.setShareEnabled(false);
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.shareEnabled, isFalse);
  });

  test(
    'upgrading preserves the current account location opt-out without giving it to B',
    () async {
      SharedPreferences.setMockInitialValues({
        'settings.share_position_with_marks': false,
        'settings.location_explained': true,
      });
      final a = LocationSharingController(accountId: 'A');
      addTearDown(a.dispose);
      await Future<void>.delayed(Duration.zero);
      expect(a.state.shareEnabled, isFalse);
      expect(a.state.asked, isTrue);
      final b = LocationSharingController(accountId: 'B');
      addTearDown(b.dispose);
      await Future<void>.delayed(Duration.zero);
      expect(b.state.asked, isFalse);
    },
  );
}

class _PendingAdapter implements HttpClientAdapter {
  final started = Completer<void>();
  final response = Completer<ResponseBody>();
  int calls = 0;
  Object? authorization;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? stream,
    Future<void>? cancelFuture,
  ) {
    calls++;
    authorization = options.headers['Authorization'];
    started.complete();
    return response.future;
  }

  @override
  void close({bool force = false}) {}
}

class _DelayedDeleteStorage implements SecureStoragePort {
  final _delegate = MemorySecureStorage();
  final deleting = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> delete({required String key}) async {
    deleting.complete();
    await release.future;
    await _delegate.delete(key: key);
  }

  @override
  Future<String?> read({required String key}) => _delegate.read(key: key);
  @override
  Future<void> write({required String key, required String value}) =>
      _delegate.write(key: key, value: value);
  @override
  Future<void> clear() => _delegate.clear();
}

class _ReentrantReadStorage implements SecureStoragePort {
  final _delegate = MemorySecureStorage();
  bool gateRead = false;
  final release = Completer<void>();
  @override
  Future<String?> read({required String key}) async {
    final gate = gateRead;
    final snapshot = await _delegate.read(key: key);
    if (gate) await release.future;
    return snapshot;
  }

  @override
  Future<void> delete({required String key}) => _delegate.delete(key: key);
  @override
  Future<void> write({required String key, required String value}) =>
      _delegate.write(key: key, value: value);
  @override
  Future<void> clear() => _delegate.clear();
}
