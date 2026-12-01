import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tourism_mobile/core/errors/app_failure.dart';
import 'package:tourism_mobile/features/home/presentation/home_screen.dart';
import 'package:tourism_mobile/features/route_execution/application/route_execution_providers.dart';
import 'package:tourism_mobile/features/route_execution/data/mock_route_execution_repository.dart';
import 'package:tourism_mobile/features/route_execution/data/route_execution_offline_store.dart';
import 'package:tourism_mobile/features/route_execution/domain/route_execution.dart';
import 'package:tourism_mobile/features/route_execution/presentation/start_route_sheet.dart';
import 'package:tourism_mobile/features/routes/application/offline_routes_provider.dart';
import 'package:tourism_mobile/features/routes/data/mock_routes_repository.dart';
import 'package:tourism_mobile/features/routes/data/offline_route_store.dart';

import '../support/test_overrides.dart';

const _routeId = 'route-south-coast';

class _Repository extends MockRouteExecutionRepository {
  var starts = 0;
  RouteExecution? active;

  @override
  Future<RouteExecution?> getActive() async => active;

  @override
  Future<RouteExecution> start(
    String routeId, {
    String? companionGroupId,
    DateTime? startedAt,
  }) async {
    starts++;
    return active = await super.start(
      routeId,
      companionGroupId: companionGroupId,
      startedAt: startedAt,
    );
  }
}

class _OfflineRepository extends _Repository {
  @override
  Future<RouteExecution?> getActive() async => throw const NetworkFailure();
}

Future<GoRouter> _open(
  WidgetTester tester,
  _Repository repository, {
  List<Override> overrides = const [],
}) async {
  for (final name in [
    'flutter.baseflow.com/geolocator',
    'flutter.baseflow.com/geolocator_updates',
  ]) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      MethodChannel(name),
      (call) async => switch (call.method) {
        'checkPermission' || 'requestPermission' => 2,
        'isLocationServiceEnabled' => true,
        _ => null,
      },
    );
  }
  tester.view
    ..physicalSize = const Size(393, 1400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpTourismAppAtHome(
    tester,
    overrides: [
      routeExecutionRepositoryProvider.overrideWithValue(repository),
      ...overrides,
    ],
  );
  return GoRouter.of(tester.element(find.byType(HomeScreen)));
}

Future<void> _pump(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  testWidgets(
    'a direct execution URL cannot start until explicitly confirmed',
    (tester) async {
      final repo = _Repository();
      final router = await _open(tester, repo);
      unawaited(
        router.push('/routes/$_routeId/execution?group=external-group'),
      );
      await _pump(tester);
      expect(repo.starts, 0);
      expect(find.text('Начать маршрут?'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await _pump(tester);
      expect(repo.starts, 0);
      expect(find.text('Начать маршрут?'), findsNothing);

      unawaited(router.push('/routes/$_routeId/execution'));
      await _pump(tester);
      await tester.tap(find.text('Запустить'));
      await _pump(tester);
      expect(repo.starts, 1);
      expect(find.text('Начать маршрут?'), findsNothing);
    },
  );

  testWidgets('an existing active execution resumes without a start prompt', (
    tester,
  ) async {
    final repo = _Repository();
    await repo.start(_routeId);
    final router = await _open(tester, repo);
    unawaited(router.push('/routes/$_routeId/execution?open=1'));
    await _pump(tester);
    expect(repo.starts, 1);
    expect(find.text('Начать маршрут?'), findsNothing);
  });

  testWidgets(
    'a typed approval is bound to the route and can be consumed only once',
    (tester) async {
      final repo = _Repository();
      final router = await _open(tester, repo);
      final approvalFuture = requestRouteStartApproval(
        tester.element(find.byType(HomeScreen)),
        config: testAppConfig,
        routeId: _routeId,
      );
      await _pump(tester);
      await tester.tap(find.text('Запустить'));
      await _pump(tester);
      final approval = await approvalFuture;
      expect(approval, isNotNull);
      expect(approval!.consume('different-route', null), isFalse);
      unawaited(router.push('/routes/$_routeId/execution', extra: approval));
      await _pump(tester);
      expect(repo.starts, 1);
      expect(find.text('Начать маршрут?'), findsNothing);
      router.pop();
      await _pump(tester);
      repo.active = null;
      unawaited(router.push('/routes/$_routeId/execution', extra: approval));
      await _pump(tester);
      expect(repo.starts, 1);
      expect(find.text('Начать маршрут?'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await _pump(tester);
    },
  );

  testWidgets('an offline direct entry cannot enqueue a start before consent', (
    tester,
  ) async {
    final repo = _OfflineRepository();
    final runs = MemoryRouteExecutionOfflineStore();
    final downloaded = MemoryOfflineRouteStore();
    await tester.runAsync(
      () async =>
          downloaded.save(await MockRoutesRepository().getRoute(_routeId)),
    );
    final router = await _open(
      tester,
      repo,
      overrides: [
        offlineRouteStoreProvider.overrideWithValue(downloaded),
        routeExecutionOfflineStoreProvider.overrideWithValue(runs),
      ],
    );
    unawaited(router.push('/routes/$_routeId/execution'));
    await _pump(tester);
    expect(runs.snapshot, isNull);
    expect(runs.entries, isEmpty);
    expect(find.text('Начать маршрут?'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await _pump(tester);
    expect(runs.snapshot, isNull);
    expect(runs.entries, isEmpty);
    unawaited(router.push('/routes/$_routeId/execution'));
    await _pump(tester);
    await tester.tap(find.text('Запустить'));
    await _pump(tester);
    expect(runs.snapshot?.routeId, _routeId);
    expect(
      runs.entries.values.where((e) => e.action == RouteExecutionAction.start),
      hasLength(1),
    );
    expect(repo.starts, 0);
  });

  testWidgets('open-only URL never starts a missing execution', (tester) async {
    final repo = _Repository();
    final router = await _open(tester, repo);
    unawaited(router.push('/routes/$_routeId/execution?open=1'));
    await _pump(tester);
    expect(repo.starts, 0);
    expect(find.text('Начать маршрут?'), findsNothing);
    expect(find.text('Прохождение уже завершено'), findsOneWidget);
  });
}
