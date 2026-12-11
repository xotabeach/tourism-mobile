import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tourism_mobile/core/design/app_iconography.dart';
import 'package:tourism_mobile/core/design/components/app_notice.dart';
import 'package:tourism_mobile/core/storage/memory_secure_storage.dart';
import 'package:tourism_mobile/core/theme/app_theme.dart';
import 'package:tourism_mobile/features/my_routes/presentation/my_routes_screen.dart';
import 'package:tourism_mobile/features/route_publish/application/route_draft_sync.dart';
import 'package:tourism_mobile/features/route_publish/application/route_publish_controller.dart';
import 'package:tourism_mobile/features/route_publish/data/api_route_publication_repository.dart';
import 'package:tourism_mobile/features/route_publish/data/route_coauthors_repository.dart';
import 'package:tourism_mobile/features/route_publish/data/route_draft_media_store.dart';
import 'package:tourism_mobile/features/route_publish/data/route_media_picker.dart';
import 'package:tourism_mobile/features/route_publish/domain/publish_route.dart';
import 'package:tourism_mobile/features/route_publish/domain/route_publish_repository.dart';
import 'package:tourism_mobile/features/route_publish/presentation/route_coauthors_section.dart';
import 'package:tourism_mobile/features/route_publish/presentation/route_publish_screen.dart';
import 'package:tourism_mobile/features/routes/application/routes_providers.dart';
import 'package:tourism_mobile/features/routes/data/mock_routes_repository.dart';
import 'package:tourism_mobile/features/routes/domain/route.dart';
import 'package:tourism_mobile/features/routes/presentation/widgets/coauthor_avatars.dart';
import 'package:tourism_mobile/features/routes/presentation/widgets/route_hero_card.dart';

import '../../support/test_overrides.dart';

// FRONTEND-65: co-authors in the app, as DESIGN-19 draws them (spec 11c D7).

class _Coauthor extends MockRouteCoauthorsRepository {
  _Coauthor();

  @override
  Future<RouteCoauthorsInfo> load(String routeId) async =>
      const RouteCoauthorsInfo(
        isOwner: false,
        ownerUserId: 'anna',
        ownerConsented: true,
        coauthors: [RouteCoauthor(userId: 'mock-user', displayName: 'Никита')],
      );
}

Widget _host(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: [
        ...testSessionOverrides(onboardingCompleted: true),
        ...overrides,
      ],
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  test('publishing waits for an explicit save to finish', () async {
    final drafts = _MemDrafts()
      ..value = RouteDraft.golden().copyWith(
        serverId: 'coauthored-1',
        ownerUserId: 'mock-user',
        title: 'Вместе по яйле',
        // The visual golden intentionally has identical endpoints; this
        // regression needs a route that can actually pass publication.
        finish: const RouteLocation(
          id: 'race-finish',
          name: 'Финиш',
          subtitle: 'Крым',
          lat: 44.5,
          lng: 34.2,
        ),
      );
    final publication = _AwaitingCoauthorsPub()..pauseSave = Completer<void>();
    final media = _NoopStore();
    final controller = RoutePublishController(
      mode: RoutePublishMode.production,
      userId: 'mock-user',
      editingExisting: true,
      drafts: drafts,
      mediaPicker: _EmptyPicker(),
      mediaStore: media,
      publication: publication,
      routes: MockRoutesRepository(),
      sync: RouteDraftSyncService(
        drafts: drafts,
        publication: publication,
        mediaStore: media,
        storage: MemorySecureStorage(),
      ),
    );
    addTearDown(controller.dispose);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final save = controller.saveDraft();
    await publication.saveStarted.future.timeout(const Duration(seconds: 2));
    expect(controller.state.isSaving, isTrue);
    expect(await controller.publish(), isNull);
    expect(publication.submits, 0);
    publication.pauseSave!.complete();
    await save;
    expect(controller.state.isSaving, isFalse);
    expect(await controller.publish(), 'coauthored-1');
    expect(publication.submits, 1);
  });

  testWidgets('the consent notice survives navigation after publishing', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);
    final drafts = _MemDrafts()
      ..value = const RouteDraft(
        serverId: 'coauthored-1',
        ownerUserId: 'mock-user',
        title: 'Вместе по яйле',
        start: RouteLocation(
          id: 'p1',
          name: 'Старт',
          subtitle: 'Крым',
          lat: 44.4,
          lng: 34.1,
        ),
        finish: RouteLocation(
          id: 'p2',
          name: 'Финиш',
          subtitle: 'Крым',
          lat: 44.5,
          lng: 34.2,
        ),
        media: [
          RouteMediaItem(
            id: 'm1',
            path: 'assets/images/publish_photo_1.jpg',
            kind: RouteMediaKind.image,
            isAsset: true,
          ),
        ],
      );
    final publication = _AwaitingCoauthorsPub();
    final router = GoRouter(
      initialLocation: '/publish',
      routes: [
        GoRoute(
          path: '/publish',
          builder: (_, _) => const RoutePublishScreen(),
        ),
        GoRoute(
          path: '/my-routes',
          builder: (_, _) => const Scaffold(body: MyRoutesScreen()),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...testSessionOverrides(onboardingCompleted: true),
          routeDraftRepositoryProvider.overrideWithValue(drafts),
          routePublicationRepositoryProvider.overrideWithValue(publication),
          routeDraftMediaStoreProvider.overrideWithValue(_NoopStore()),
          routePublishEditingExistingProvider.overrideWith((ref) => true),
          routeCoauthorsRepositoryProvider.overrideWithValue(_Coauthor()),
          routesRepositoryProvider.overrideWithValue(MockRoutesRepository()),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    final publish = find.text('Опубликовать маршрут');
    await tester.ensureVisible(publish);
    await tester.tap(publish);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MyRoutesScreen), findsOneWidget);
    expect(
      find.text(
        'После согласия соавтора маршрут автоматически будет подан на публикацию',
      ),
      findsOneWidget,
    );
    expect(publication.submits, 1);
    expect(publication.saves, 0);
    expect(tester.takeException(), isNull);
    dismissAppNotice();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('a route reads its co-authors and names them all', () {
    final route = RouteSummary.fromJson({
      'id': 'r1',
      'name': 'Гора Чок-Сары-Кая',
      'slug': 'chok',
      'short_description': null,
      'stops_count': 3,
      'author_label': 'Никита',
      'coauthors': [
        {'user_id': 'a', 'display_name': 'Андрей', 'consented': true},
      ],
    });
    expect(route.coauthors.single.displayName, 'Андрей');
    expect(route.coauthors.single.consented, isTrue);
    expect(CoauthorAvatars.names('Никита', ['Андрей']), 'Никита и Андрей');
    expect(
      CoauthorAvatars.names('Никита', ['Андрей', 'Оля']),
      'Никита, Андрей и Оля',
    );
  });

  testWidgets(
    'the card says «Никита и Андрей», «Соавторство путешественников»',
    (tester) async {
      const route = RouteSummary(
        id: 'r1',
        name: 'Гора Чок-Сары-Кая',
        slug: 'chok',
        shortDescription: null,
        stopsCount: 3,
        authorLabel: 'Никита',
        ownerUserId: 'nikita',
        coauthors: [RouteCoauthor(userId: 'andrey', displayName: 'Андрей')],
      );
      await tester.pumpWidget(
        _host(
          const SizedBox(
            width: 361,
            child: RouteHeroCard(route: route, interactive: false, height: 295),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Никита и Андрей'), findsOneWidget);
      expect(find.text('Соавторство путешественников'), findsOneWidget);
      expect(find.byType(CoauthorAvatars), findsOneWidget);
      expect(find.text('Маршрут'), findsNothing);
      for (final asset in [
        AppIconography.chatCardLocality,
        AppIconography.chatCardDistance,
      ]) {
        expect(
          find.byWidgetPredicate(
            (widget) => widget is AppAssetIcon && widget.asset == asset,
          ),
          findsOneWidget,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final variant in RouteCardVariant.values) {
    testWidgets(
      'coauthored ${variant.name} uses shared locality and distance icons',
      (tester) async {
        const route = RouteSummary(
          id: 'metadata-route',
          name: 'Гора Чок-Сары-Кая',
          slug: 'chok',
          shortDescription: null,
          stopsCount: 3,
          distanceMeters: 8600,
          authorLabel: 'Никита',
          ownerUserId: 'nikita',
          coauthors: [RouteCoauthor(userId: 'andrey', displayName: 'Андрей')],
        );
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: 361,
              child: RouteHeroCard(
                route: route,
                variant: variant,
                interactive: false,
                height: 360,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Никита и Андрей'), findsOneWidget);
        expect(find.text('Крым'), findsOneWidget);
        expect(find.text('8,6 км'), findsOneWidget);
        for (final asset in [
          AppIconography.chatCardLocality,
          AppIconography.chatCardDistance,
        ]) {
          expect(
            find.byWidgetPredicate(
              (widget) => widget is AppAssetIcon && widget.asset == asset,
            ),
            findsOneWidget,
          );
        }
        expect(find.byIcon(Icons.near_me_outlined), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('the owner picks co-authors and sees the mutual consent', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(393, 1200);
    addTearDown(tester.view.reset);
    var chosen = <String>{};
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, setState) => RouteCoauthorsSection(
            u: (v) => v,
            routeId: 'r1',
            selected: chosen,
            onChanged: (ids) => setState(() => chosen = ids),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Соавторство:'), findsOneWidget);
    expect(find.text('Обоюдное согласие'), findsNothing);

    await tester.tap(find.text('Добавить'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Андрей'));
    await tester.pump();
    expect(chosen, {'friend-1'});
    expect(find.text('Обоюдное согласие'), findsOneWidget);
    expect(find.text('Никита и Андрей'), findsOneWidget);

    // The search narrows the people.
    await tester.enterText(
      find.byKey(const ValueKey('coauthor-search')),
      'мар',
    );
    await tester.pump();
    expect(find.text('Марина'), findsOneWidget);
    expect(find.text('Глеб'), findsNothing);
  });

  testWidgets('a co-author sees the offer and may decline', (tester) async {
    var left = false;
    await tester.pumpWidget(
      _host(
        RouteCoauthorsSection(
          u: (v) => v,
          routeId: 'r1',
          selected: null,
          onChanged: (_) {},
          onLeft: () => left = true,
        ),
        overrides: [
          routeCoauthorsRepositoryProvider.overrideWithValue(_Coauthor()),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Вас позвали в соавторы'), findsOneWidget);
    expect(find.text('Добавить'), findsNothing);
    await tester.tap(find.text('Отказаться от соавторства'));
    await tester.pump();
    expect(left, isTrue);
  });

  test(
    'co-authored publish skips redundant save when clean and shows consent notice',
    () async {
      final drafts = _MemDrafts()
        ..value = const RouteDraft(
          serverId: 'coauthored-1',
          ownerUserId: 'mock-user',
          title: 'Вместе по яйле',
          start: RouteLocation(
            id: 'p1',
            name: 'Старт',
            subtitle: 'Крым',
            lat: 44.4,
            lng: 34.1,
          ),
          finish: RouteLocation(
            id: 'p2',
            name: 'Финиш',
            subtitle: 'Крым',
            lat: 44.5,
            lng: 34.2,
          ),
          media: [
            RouteMediaItem(
              id: 'm1',
              path: '/media/routes/1.webp',
              kind: RouteMediaKind.image,
              isRemote: true,
            ),
          ],
        );
      final pub = _AwaitingCoauthorsPub();
      final mediaStore = _NoopStore();
      final controller = RoutePublishController(
        mode: RoutePublishMode.production,
        userId: 'mock-user',
        editingExisting: true,
        drafts: drafts,
        mediaPicker: _EmptyPicker(),
        mediaStore: mediaStore,
        publication: pub,
        routes: MockRoutesRepository(),
        sync: RouteDraftSyncService(
          drafts: drafts,
          publication: pub,
          mediaStore: mediaStore,
          storage: MemorySecureStorage(),
        ),
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      final id = await controller.publish();
      expect(id, 'coauthored-1');
      expect(pub.saves, 0);
      expect(pub.submits, 1);
      expect(
        controller.state.message,
        'После согласия соавтора маршрут автоматически будет подан на публикацию',
      );
    },
  );
}

class _MemDrafts implements RouteDraftRepository {
  RouteDraft? value;

  @override
  Future<void> delete() async => value = null;

  @override
  Future<RouteDraft?> load() async => value;

  @override
  Future<void> save(RouteDraft draft) async => value = draft;
}

class _EmptyPicker implements RouteMediaPicker {
  @override
  Future<RouteMediaItem?> pick(RouteMediaSource source) async => null;

  @override
  Future<List<RouteMediaItem>> pickMany(
    RouteMediaSource source, {
    required int limit,
  }) async => const [];
}

class _NoopStore implements RouteDraftMediaStore {
  @override
  Future<void> clearAll() async {}

  @override
  Future<String> keep(String path) async => path;

  @override
  Future<void> purgeExpired({Set<String> inUse = const {}}) async {}

  @override
  Future<String?> resolve(String path) async => path;
}

class _AwaitingCoauthorsPub implements RoutePublicationRepository {
  static const _inner = InMemoryRoutePublicationRepository();
  var saves = 0;
  var submits = 0;
  final saveStarted = Completer<void>();
  Completer<void>? pauseSave;

  @override
  Future<void> discardDraft(String routeId) => _inner.discardDraft(routeId);

  @override
  Future<void> discardRevision(String routeId) =>
      _inner.discardRevision(routeId);

  @override
  Future<RouteDraft> loadForEdit(String routeId) => _inner.loadForEdit(routeId);

  @override
  Future<RouteDraftPreview> previewRoute({
    required List<String> placeIds,
    String transportMode = 'walk',
    List<Map<String, Object?>> authorPoints = const [],
  }) => _inner.previewRoute(
    placeIds: placeIds,
    transportMode: transportMode,
    authorPoints: authorPoints,
  );

  @override
  Future<RoutePublicationReceipt> saveDraft(
    RouteDraft draft, {
    void Function(String localMediaId, String serverMediaId)? onMediaUploaded,
  }) async {
    saves++;
    if (!saveStarted.isCompleted) saveStarted.complete();
    await pauseSave?.future;
    return _inner.saveDraft(draft, onMediaUploaded: onMediaUploaded);
  }

  @override
  Future<RoutePublicationReceipt> submit(RouteDraft draft) async {
    submits++;
    return RoutePublicationReceipt(
      id: draft.serverId!,
      status: RoutePublicationStatus.draft,
      updatedAt: DateTime.utc(2026, 12, 8),
      awaitingCoauthors: true,
    );
  }

  @override
  Future<RoutePublicationReceipt> withdraw(String routeId) =>
      _inner.withdraw(routeId);
}
