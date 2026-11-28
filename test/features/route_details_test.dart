import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tourism_mobile/app.dart';
import 'package:tourism_mobile/core/theme/app_images.dart';
import 'package:tourism_mobile/features/articles/application/articles_providers.dart';
import 'package:tourism_mobile/features/articles/domain/article.dart';
import 'package:tourism_mobile/features/articles/presentation/widgets/article_card.dart';
import 'package:tourism_mobile/features/home/presentation/home_screen.dart';
import 'package:tourism_mobile/features/places/presentation/place_details_screen.dart';
import 'package:tourism_mobile/features/route_execution/application/location_sharing.dart';
import 'package:tourism_mobile/features/route_execution/presentation/start_route_sheet.dart';
import 'package:tourism_mobile/features/routes/application/route_reviews_providers.dart';
import 'package:tourism_mobile/features/routes/application/routes_providers.dart';
import 'package:tourism_mobile/features/routes/data/route_reviews_repository.dart';
import 'package:tourism_mobile/features/routes/domain/route.dart';
import 'package:tourism_mobile/features/routes/presentation/route_details_screen.dart';
import 'package:tourism_mobile/features/routes/presentation/widgets/route_collapsing_header.dart';
import 'package:tourism_mobile/features/routes/presentation/widgets/route_hero_card.dart';
import 'package:tourism_mobile/features/routes/presentation/widgets/route_media_header.dart';
import 'package:tourism_mobile/features/routes/presentation/widgets/route_swipe_deck.dart';
import 'package:tourism_mobile/routing/app_router.dart';
import 'package:tourism_mobile/routing/shell/app_shell_screen.dart';

import '../support/test_overrides.dart';

double _headerPaintExtent(WidgetTester tester) {
  final render = tester.renderObject<RenderSliverPersistentHeader>(
    find.byType(SliverPersistentHeader),
  );
  return render.geometry!.paintExtent;
}

Future<Element> _openRouteDetails(
  WidgetTester tester, {
  List<Override> overrides = const [],
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(393, 852);
  addTearDown(() {
    tester.view
      ..resetDevicePixelRatio()
      ..resetPhysicalSize();
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...testSessionOverrides(onboardingCompleted: true),
        ...overrides,
      ],
      child: const TourismApp(),
    ),
  );
  await tester.pumpAndSettle();
  final welcomeCta = find.text('Начать путешествие');
  if (welcomeCta.evaluate().isNotEmpty) {
    await tester.tap(welcomeCta);
    await tester.pumpAndSettle();
  }

  await tester.tap(find.bySemanticsLabel('Маршруты'));
  await tester.pumpAndSettle();
  final coachButton = tester.widget<InkWell>(
    find
        .ancestor(of: find.text('Хорошо'), matching: find.byType(InkWell))
        .first,
  );
  coachButton.onTap!();
  await tester.pumpAndSettle();
  final shellNavElement = tester.element(find.byType(AppFloatingNavBar));
  await tester.tap(find.text('Классика Южного берега').first);
  await tester.pumpAndSettle();
  return shellNavElement;
}

bool _isSelected(WidgetTester tester, Pattern semanticsLabel) {
  return tester
          .getSemantics(find.bySemanticsLabel(semanticsLabel))
          .flagsCollection
          .isSelected ==
      Tristate.isTrue;
}

class _LocationExplained extends LocationSharingController {
  _LocationExplained() {
    state = const LocationSharingState(asked: true);
  }
}

void main() {
  testWidgets(
    'own review is pinned and reply/photo interactions stay available',
    (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(393, 1100);
      addTearDown(() {
        tester.view
          ..resetDevicePixelRatio()
          ..resetPhysicalSize();
      });
      const summary = RouteSummary(
        id: 'review-route',
        name: 'Маршрут с отзывами',
        slug: 'review-route',
        shortDescription: 'Описание',
        stopsCount: 0,
        visibility: 'public',
        publicationStatus: 'published',
      );
      const detail = RouteDetail(
        id: 'review-route',
        name: 'Маршрут с отзывами',
        slug: 'review-route',
        shortDescription: 'Описание',
        description: 'Описание маршрута',
        stopsCount: 0,
        visibility: 'public',
        publicationStatus: 'published',
        media: [],
        stops: [],
      );
      final own = RouteReview(
        id: 'own-review',
        routeId: 'review-route',
        authorUserId: 'mock-user',
        authorDisplayName: 'Никита',
        authorRankTitle: 'Эксперт',
        body: 'Мой опубликованный отзыв',
        rating: 5,
        status: 'published',
        createdAt: DateTime.now().toUtc(),
        media: const [
          RouteReviewMedia(
            id: 'photo-1',
            url: AppImages.coastPineTwilight,
            sortOrder: 0,
          ),
        ],
      );
      final other = RouteReview(
        id: 'other-review',
        routeId: 'review-route',
        authorUserId: 'other-user',
        authorDisplayName: 'Анна',
        authorRankTitle: 'Путешественник',
        body: 'Отзыв другого путешественника',
        rating: 4,
        status: 'published',
        createdAt: DateTime.now().toUtc(),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testSessionOverrides(onboardingCompleted: true),
            routeDetailProvider.overrideWith((ref, id) async => detail),
            routeReviewsProvider.overrideWith(
              (ref, id) async => RouteReviewsPage(
                items: [other, own],
                total: 2,
                ratingCount: 2,
                averageRating: 4.5,
              ),
            ),
            myRouteReviewsProvider.overrideWith((ref) async => [own]),
          ],
          child: const MaterialApp(
            home: RouteDetailsScreen(
              routeId: 'review-route',
              initialRoute: summary,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('route-comments-tab')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('own-review-pinned-label')),
        findsOneWidget,
      );
      expect(find.text('Ваш отзыв:'), findsNothing);
      expect(find.text('Мой опубликованный отзыв'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('own-review-pinned-own-review')),
          matching: find.byWidgetPredicate(
            (widget) => widget is Icon && widget.icon == Icons.close_rounded,
          ),
        ),
        findsNothing,
      );

      final photo = find.bySemanticsLabel('Открыть фото отзыва').first;
      await tester.ensureVisible(photo);
      await tester.tap(photo);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('review-photo-fullscreen')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Закрыть'));
      await tester.pumpAndSettle();

      final reply = find.text('Ответить').last;
      await tester.ensureVisible(reply);
      await tester.tap(reply);
      await tester.pumpAndSettle();
      expect(find.text('Ваш ответ:'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('review-reply-composer-context')),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 400));
    },
  );

  testWidgets('owner can preview a route pending moderation', (tester) async {
    final handle = tester.ensureSemantics();
    const summary = RouteSummary(
      id: 'pending-route',
      name: 'Маршрут на проверке',
      slug: 'pending-route',
      shortDescription: 'Описание',
      stopsCount: 0,
      ownerUserId: 'mock-user',
      visibility: 'private',
      publicationStatus: 'pending_review',
      source: 'user_created',
    );
    const detail = RouteDetail(
      id: 'pending-route',
      name: 'Маршрут на проверке',
      slug: 'pending-route',
      shortDescription: 'Описание',
      description: 'Полное описание маршрута',
      stopsCount: 0,
      ownerUserId: 'mock-user',
      visibility: 'private',
      publicationStatus: 'pending_review',
      source: 'user_created',
      media: [
        RouteDetailMedia(
          id: 'photo-1',
          url: AppImages.coastPineTwilight,
          kind: 'image',
          position: 0,
        ),
        RouteDetailMedia(
          id: 'photo-2',
          url: AppImages.capeFiolentFog,
          kind: 'image',
          position: 1,
        ),
      ],
      stops: [],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...testSessionOverrides(onboardingCompleted: true),
          ownRouteDetailProvider.overrideWith((ref, id) async => detail),
        ],
        child: const MaterialApp(
          home: RouteDetailsScreen(
            routeId: 'pending-route',
            initialRoute: summary,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('route-owner-status')), findsOneWidget);
    expect(find.text('На модерации'), findsOneWidget);
    expect(find.bySemanticsLabel('Добавить в избранное'), findsNothing);
    expect(_isSelected(tester, 'О маршруте'), isTrue);
    expect(_isSelected(tester, 'Комментарии'), isFalse);
    await tester.tap(find.byKey(const ValueKey('route-comments-tab')));
    await tester.pumpAndSettle();
    expect(_isSelected(tester, 'О маршруте'), isFalse);
    expect(_isSelected(tester, 'Комментарии'), isTrue);
    expect(
      find.byKey(const ValueKey('reviews-unpublished-hint')),
      findsOneWidget,
    );
    expect(find.text('Ваш отзыв'), findsNothing);
    expect(
      tester
          .widget<RouteCollapsingHeader>(find.byType(RouteCollapsingHeader))
          .images,
      hasLength(2),
    );
    handle.dispose();
  });

  testWidgets('route tabs switch between route info and comments', (
    tester,
  ) async {
    await _openRouteDetails(tester);

    expect(find.text('Карта маршрута:'), findsOneWidget);
    expect(find.text('Ваш отзыв:'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('route-comments-tab')));
    await tester.pumpAndSettle();

    expect(find.text('Карта маршрута:'), findsNothing);
    expect(find.text('Ваш отзыв:'), findsOneWidget);
    expect(find.text('Читать отзыв полностью'), findsOneWidget);

    await tester.ensureVisible(find.text('Читать отзыв полностью'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Читать отзыв полностью'));
    await tester.pumpAndSettle();

    expect(find.text('Свернуть отзыв'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    await tester.drag(
      find.byKey(const ValueKey('route-details-list')),
      const Offset(0, 900),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('route-about-tab')));
    await tester.pumpAndSettle();

    expect(find.text('Карта маршрута:'), findsOneWidget);
    expect(find.text('Ваш отзыв:'), findsNothing);
  });

  testWidgets('route hero starts expanded and shrinks on scroll', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _openRouteDetails(tester);

    expect(find.byType(RouteCollapsingHeader), findsOneWidget);
    expect(
      _headerPaintExtent(tester),
      closeTo(RouteCollapsingHeader.expandedHeight, 0.5),
    );

    await tester.drag(
      find.byKey(const ValueKey('route-details-list')),
      const Offset(0, -220),
    );
    await tester.pumpAndSettle();

    final collapsed = _headerPaintExtent(tester);
    expect(collapsed, lessThan(RouteCollapsingHeader.expandedHeight - 40));
    expect(collapsed, lessThanOrEqualTo(120));

    handle.dispose();
  });

  testWidgets('tapping route cover expands the gallery', (tester) async {
    final handle = tester.ensureSemantics();
    await _openRouteDetails(tester);

    expect(
      _headerPaintExtent(tester),
      closeTo(RouteCollapsingHeader.expandedHeight, 0.5),
    );

    await tester.tap(
      find.bySemanticsLabel(
        'Обложка маршрута, нажмите, чтобы раскрыть галерею',
      ),
    );
    await tester.pumpAndSettle();

    const galleryMax = 852 * RouteCollapsingHeader.galleryHeightFactor;
    expect(_headerPaintExtent(tester), closeTo(galleryMax, 1.5));
    expect(find.bySemanticsLabel('Галерея маршрута раскрыта'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('route cover photos can be swiped horizontally', (tester) async {
    await _openRouteDetails(tester);

    final pageView = find.descendant(
      of: find.byType(RouteCollapsingHeader),
      matching: find.byType(PageView),
    );
    expect(pageView, findsOneWidget);

    final controller = tester.widget<PageView>(pageView).controller;
    expect(controller, isNotNull);
    expect(controller!.page ?? 0, closeTo(0, 0.05));

    await tester.drag(pageView, const Offset(-280, 0));
    await tester.pumpAndSettle();

    // Catalog covers are a single photo (no bundled mock gallery extras).
    expect(controller.page ?? 0, closeTo(0, 0.05));
  });

  testWidgets('scrolling keeps the hero collapsed until scrolled back', (
    tester,
  ) async {
    await _openRouteDetails(tester);

    expect(
      _headerPaintExtent(tester),
      closeTo(RouteCollapsingHeader.expandedHeight, 0.5),
    );

    await tester.drag(
      find.byKey(const ValueKey('route-details-list')),
      const Offset(0, -220),
    );
    await tester.pumpAndSettle();

    final afterScroll = _headerPaintExtent(tester);
    expect(afterScroll, lessThan(RouteCollapsingHeader.expandedHeight - 40));

    final scrollable = find
        .descendant(
          of: find.byKey(const ValueKey('route-details-list')),
          matching: find.byType(Scrollable),
        )
        .first;
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      greaterThan(0),
    );

    await tester.drag(
      find.byKey(const ValueKey('route-details-list')),
      const Offset(0, 280),
    );
    await tester.pumpAndSettle();
    expect(
      _headerPaintExtent(tester),
      closeTo(RouteCollapsingHeader.expandedHeight, 0.5),
    );
  });

  testWidgets('map and stop selection does not reposition the page', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _openRouteDetails(tester);

    final pinLabel = RegExp('Точка 2, Ливадийский дворец');
    final stopLabel = RegExp('Показать остановку 2 на карте');

    await tester.ensureVisible(find.bySemanticsLabel(pinLabel));
    await tester.pumpAndSettle();
    expect(_isSelected(tester, pinLabel), isFalse);

    final scrollable = find
        .descendant(
          of: find.byKey(const ValueKey('route-details-list')),
          matching: find.byType(Scrollable),
        )
        .first;
    var position = tester.state<ScrollableState>(scrollable).position.pixels;
    await tester.tap(find.bySemanticsLabel(pinLabel));
    await tester.pumpAndSettle();
    expect(_isSelected(tester, pinLabel), isTrue);
    expect(_isSelected(tester, stopLabel), isTrue);
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      closeTo(position, 0.01),
    );

    await tester.ensureVisible(find.bySemanticsLabel(stopLabel));
    await tester.pumpAndSettle();
    position = tester.state<ScrollableState>(scrollable).position.pixels;
    await tester.tap(find.bySemanticsLabel(stopLabel));
    await tester.pumpAndSettle();
    expect(_isSelected(tester, pinLabel), isTrue);
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      closeTo(position, 0.01),
    );

    handle.dispose();
  });

  testWidgets('similar routes use the full viewport width', (tester) async {
    await _openRouteDetails(tester);

    final section = find.byKey(const ValueKey('similar-routes-full-bleed'));
    await tester.ensureVisible(section);
    await tester.pumpAndSettle();

    expect(tester.getSize(section).width, 393);
    final list = find.byKey(const ValueKey('similar-routes-list'));
    expect(list, findsOneWidget);
    expect(
      find.descendant(of: list, matching: find.byType(RouteHeroCard)),
      findsWidgets,
    );
    final cardSize = tester.getSize(
      find.descendant(of: list, matching: find.byType(RouteHeroCard)).first,
    );
    expect(cardSize, const Size(250, 210));
    expect(cardSize.width / cardSize.height, closeTo(361 / 304, 0.01));
    expect(
      find.descendant(of: list, matching: find.byType(Hero)),
      findsNothing,
    );
  });

  testWidgets('details navigation expands from the active home item', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final shellNavBefore = await _openRouteDetails(tester);
    final shellNavAfter = tester.element(find.byType(AppFloatingNavBar));
    expect(identical(shellNavBefore, shellNavAfter), isTrue);
    expect(
      tester
          .widget<AppFloatingNavBar>(find.byType(AppFloatingNavBar))
          .detailMode,
      isTrue,
    );

    expect(
      find.bySemanticsLabel('Развернуть навигацию, выбран раздел Главная'),
      findsOneWidget,
    );
    final compactButton = tester.getRect(find.byType(RouteStartButton));
    final compactBar = tester.getRect(
      find.byKey(const ValueKey('app-shell-bottom-bar')),
    );
    expect(compactButton.left, greaterThan(compactBar.left + 58));
    expect(compactButton.top, closeTo(compactBar.bottom - 58, 0.01));

    await tester.tap(find.byKey(const ValueKey('expand-detail-navigation')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    final movingButton = tester.getRect(find.byType(RouteStartButton));
    expect(movingButton.top, lessThan(compactButton.top));
    expect(movingButton.top, greaterThanOrEqualTo(compactBar.top));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Главная'), findsOneWidget);
    expect(find.byType(RouteCollapsingHeader), findsOneWidget);
    final expandedButton = tester.getRect(find.byType(RouteStartButton));
    expect(expandedButton.bottom, lessThanOrEqualTo(compactBar.bottom - 68));

    await tester.tap(find.bySemanticsLabel('Маршруты'));
    await tester.pump();
    expect(find.byType(RouteStartButton), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(RouteSwipeDeck), findsOneWidget);
    expect(find.text('Хорошо'), findsNothing);

    handle.dispose();
  });

  testWidgets('stop arrow opens the place details screen', (tester) async {
    await _openRouteDetails(tester);

    final arrow = find.ancestor(
      of: find.byTooltip('Открыть место'),
      matching: find.byType(IconButton),
    );
    await tester.ensureVisible(arrow.at(1));
    await tester.pumpAndSettle();
    await tester.tap(arrow.at(1));
    await tester.pumpAndSettle();

    expect(find.byType(PlaceDetailsScreen), findsOneWidget);
    expect(find.text('Ливадийский дворец'), findsWidgets);
    expect(find.textContaining('Ялтинской конференции'), findsOneWidget);
    expect(
      GoRouter.of(
        tester.element(find.byType(PlaceDetailsScreen)),
      ).state.uri.path,
      contains('/place/'),
    );

    await tester.tap(find.byKey(const ValueKey('place-details-back')));
    await tester.pumpAndSettle();

    final path = GoRouter.of(
      tester.element(find.byType(AppFloatingNavBar)),
    ).state.uri.path;
    // Back must return to the route details we came from, not the places catalog.
    expect(find.byType(PlaceDetailsScreen), findsNothing);
    expect(find.text('Места Крыма'), findsNothing);
    expect(path, startsWith('/routes/'));
    expect(path.contains('/place/'), isFalse, reason: 'path=$path');
    expect(
      find.byKey(const ValueKey('route-details-title')),
      findsOneWidget,
      reason: 'path=$path',
    );
    expect(
      tester
          .widget<AppFloatingNavBar>(find.byType(AppFloatingNavBar))
          .currentIndex,
      1,
    );
    expect(
      tester
          .widget<AppFloatingNavBar>(find.byType(AppFloatingNavBar))
          .detailMode,
      isTrue,
    );
  });

  testWidgets('"Статьи об этом маршруте" does not overlap "Похожие маршруты"', (
    tester,
  ) async {
    final article = ArticleSummary(
      id: 'article-south-coast-1',
      title: 'Три дня на Южном берегу без машины',
      status: ArticleStatus.published,
      authorUserId: 'author-1',
      authorDisplayName: 'Автор',
      createdAt: DateTime(2026, 1, 1),
      relatedRouteId: 'route-south-coast',
    );

    await _openRouteDetails(
      tester,
      overrides: [
        articlesForRouteProvider('route-south-coast').overrideWith(
          (ref) async => ArticleListPage(items: [article], total: 1),
        ),
      ],
    );
    await tester.pumpAndSettle();

    final articleCard = find.byType(ArticleCard).first;
    final similarRoutesTitle = find.text('Похожие маршруты:');
    expect(articleCard, findsWidgets);
    expect(similarRoutesTitle, findsOneWidget);

    final articleCardBottom = tester.getBottomLeft(articleCard).dy;
    final similarRoutesTop = tester.getTopLeft(similarRoutesTitle).dy;
    expect(
      articleCardBottom,
      lessThanOrEqualTo(similarRoutesTop),
      reason:
          'the articles row (bottom=$articleCardBottom) must not paint '
          'past the start of "Похожие маршруты" (top=$similarRoutesTop)',
    );
  });

  testWidgets('«Пройти маршрут» starts the run only after «Запустить»', (
    tester,
  ) async {
    // The one-time location card needs the platform plugin, absent here;
    // this test starts after it was shown.
    final shell = await _openRouteDetails(
      tester,
      overrides: [
        locationSharingProvider.overrideWith((ref) => _LocationExplained()),
      ],
    );
    String location() => GoRouter.of(
      shell,
    ).routerDelegate.currentConfiguration.last.matchedLocation;
    final detailsPath = location();
    expect(detailsPath, startsWith('/routes/'));

    Future<void> tapStart() async {
      await tester.tap(find.text('Пройти маршрут').last);
      await tester.pumpAndSettle();
    }

    await tapStart();
    expect(find.text('Начать маршрут?'), findsOneWidget);
    expect(find.byType(StartRouteSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(StartRouteSheet),
        matching: find.text('Классика Южного берега'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.byType(StartRouteSheet), findsNothing);
    expect(location(), detailsPath);

    // Closing the sheet by the barrier goes nowhere either.
    await tapStart();
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(find.byType(StartRouteSheet), findsNothing);
    expect(location(), detailsPath);

    await tapStart();
    await tester.tap(find.text('Запустить'));
    await tester.pumpAndSettle();
    expect(location(), '$detailsPath/execution');
  });

  testWidgets('route opened from an article asks before starting', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const location = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger = tester.binding.defaultBinaryMessenger;
    var permissionRequests = 0;
    var pendingPermissionChecks = 0;
    Completer<int>? permissionCheck;
    messenger.setMockMethodCallHandler(location, (call) async {
      if (call.method == 'requestPermission') permissionRequests++;
      if (call.method == 'checkPermission' && permissionCheck != null) {
        pendingPermissionChecks++;
        return permissionCheck.future;
      }
      return call.method == 'checkPermission' ? 0 : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(location, null));
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);
    await pumpTourismAppAtHome(tester);

    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
    String currentPath() =>
        router.routerDelegate.currentConfiguration.last.matchedLocation;

    unawaited(
      router.pushNamed(
        AppRouteNames.articleDetails,
        pathParameters: {'id': 'mock-article-1'},
      ),
    );
    await tester.pumpAndSettle();
    final articlePath = currentPath();
    expect(articlePath, '/articles/mock-article-1');

    const routeId = 'route-south-coast';
    unawaited(
      router.pushNamed(
        AppRouteNames.routeDetailsStandalone,
        pathParameters: {'id': routeId},
      ),
    );
    await tester.pumpAndSettle();
    expect(currentPath(), '/route/$routeId');

    final startButton = find.text('Пройти маршрут');
    final delayedCheck = Completer<int>();
    permissionCheck = delayedCheck;
    await tester.tap(startButton);
    await tester.pump();
    await tester.tap(startButton);
    await tester.pump();
    expect(pendingPermissionChecks, 1);
    permissionCheck = null;
    delayedCheck.complete(0);
    await tester.pumpAndSettle();
    expect(find.text('Разрешить геолокацию'), findsOneWidget);
    expect(find.byType(StartRouteSheet), findsNothing);
    expect(currentPath(), '/route/$routeId');
    await tester.tap(find.text('Не сейчас'));
    await tester.pumpAndSettle();
    expect(find.byType(StartRouteSheet), findsOneWidget);
    expect(permissionRequests, 0);

    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(currentPath(), '/route/$routeId');
    await tester.tap(startButton);
    await tester.pumpAndSettle();
    expect(find.text('Разрешить геолокацию'), findsNothing);
    await tester.tap(find.text('Запустить'));
    await tester.pumpAndSettle();
    expect(currentPath(), '/routes/$routeId/execution');

    router.pop();
    await tester.pumpAndSettle();
    expect(currentPath(), '/route/$routeId');
    router.pop();
    await tester.pumpAndSettle();
    expect(currentPath(), articlePath);
  });
}
