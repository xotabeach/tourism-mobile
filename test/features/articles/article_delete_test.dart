import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:tourism_mobile/core/errors/app_failure.dart';
import 'package:tourism_mobile/core/theme/app_theme.dart';
import 'package:tourism_mobile/features/articles/application/articles_providers.dart';
import 'package:tourism_mobile/features/articles/domain/article.dart';
import 'package:tourism_mobile/features/articles/domain/articles_repository.dart';
import 'package:tourism_mobile/features/articles/presentation/article_details_screen.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';

import '../../support/test_overrides.dart';

final _captureKey = GlobalKey();

Article _article({
  String owner = 'mock-user',
  ArticleStatus status = ArticleStatus.published,
}) => Article(
  id: 'article-delete',
  title: 'Пешком к морю',
  status: status,
  authorUserId: owner,
  authorDisplayName: 'Никита',
  createdAt: DateTime.utc(2026, 12, 12),
  blocks: const [
    ArticleBlock(
      id: 'text-1',
      position: 0,
      blockType: ArticleBlockType.text,
      textContent:
          'Прогулка начинается у смотровой площадки. По дороге к морю '
          'останавливаемся полюбоваться скалами и открытой бухтой.',
    ),
  ],
);

class _Repository implements ArticlesRepository {
  _Repository(this.article);

  final Article article;
  int deletes = 0;
  bool deleted = false;
  Future<void> Function()? onDelete;

  @override
  Future<Article> getArticle(String id) async {
    if (deleted) throw const NotFoundFailure();
    return article;
  }

  @override
  Future<void> deleteArticle(String id) async {
    expect(id, article.id);
    deletes++;
    await onDelete?.call();
    deleted = true;
  }

  ArticleListPage get _page => ArticleListPage(
    items: deleted
        ? []
        : [
            ArticleSummary(
              id: article.id,
              title: article.title,
              status: article.status,
              authorUserId: article.authorUserId,
              authorDisplayName: article.authorDisplayName,
              createdAt: article.createdAt,
            ),
          ],
    total: deleted ? 0 : 1,
  );

  @override
  Future<ArticleListPage> listArticles({
    String? relatedRouteId,
    String? relatedPlaceId,
    String? authorUserId,
    String? query,
    ArticleFeedSort sort = ArticleFeedSort.newest,
    int limit = 20,
    int offset = 0,
  }) async => _page;

  @override
  Future<ArticleListPage> listMyArticles({
    int limit = 20,
    int offset = 0,
  }) async => _page;

  @override
  Future<ArticleListPage> listSaved({int limit = 20, int offset = 0}) async =>
      _page;

  @override
  Future<ArticleListPage> listRelated(String id) async =>
      const ArticleListPage(items: [], total: 0);

  @override
  Future<ArticleCommentPage> listComments(
    String id, {
    int limit = 50,
    int offset = 0,
  }) async => const ArticleCommentPage(items: [], total: 0);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used');
}

Future<GoRouter> _open(
  WidgetTester tester,
  _Repository repository, {
  bool standalone = false,
}) async {
  final router = GoRouter(
    initialLocation: standalone ? '/articles/article-delete' : '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: TextButton(
            onPressed: () => context.push('/articles/article-delete'),
            child: const Text('Открыть статью'),
          ),
        ),
      ),
      GoRoute(
        path: '/articles/:id',
        builder: (context, state) =>
            ArticleDetailsScreen(articleId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) =>
            const Scaffold(body: Text('Профиль после удаления')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...testSessionOverrides(onboardingCompleted: true),
        articlesRepositoryProvider.overrideWithValue(repository),
      ],
      child: RepaintBoundary(
        key: _captureKey,
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          routerConfig: router,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (!standalone) {
    await tester.tap(find.text('Открыть статью'));
    await tester.pumpAndSettle();
  }
  return router;
}

Future<void> _prompt(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Удалить статью'));
  // The disabled delete action animates while confirmation is open.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.text('Удалить статью?'), findsOneWidget);
}

Future<void> _capture(WidgetTester tester, String name) async {
  final path =
      Platform.environment['ARTICLE_DELETE_CAPTURES'] ??
      '/Users/nikita/mobile_travel_app/agent-pipeline/.local/profile-fix-20261211';
  final boundary =
      _captureKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final picture = await boundary.toImage(pixelRatio: 2);
    final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
    await Directory(path).create(recursive: true);
    await File('$path/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    picture.dispose();
  });
}

Future<void> _close(WidgetTester tester, GoRouter router) async {
  await tester.pumpWidget(const SizedBox.shrink());
  router.dispose();
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await (FontLoader('Rubik')
          ..addFont(rootBundle.load('assets/fonts/Rubik-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Rubik-Medium.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Rubik-SemiBold.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Rubik-Bold.ttf')))
        .load();
    var sdk = File(Platform.resolvedExecutable).parent;
    while (!File('${sdk.path}/bin/flutter').existsSync()) {
      if (sdk.parent.path == sdk.path) {
        throw StateError('Flutter SDK not found');
      }
      sdk = sdk.parent;
    }
    await (FontLoader('MaterialIcons')..addFont(
          File(
            '${sdk.path}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
  });
  for (final status in ArticleStatus.values) {
    testWidgets('only live own article has delete action: ${status.name}', (
      tester,
    ) async {
      final repository = _Repository(_article(status: status));
      final router = await _open(tester, repository);
      expect(
        find.bySemanticsLabel('Удалить статью'),
        status == ArticleStatus.deleted ? findsNothing : findsOneWidget,
      );
      expect(repository.deletes, 0);
      await _close(tester, router);
    });
  }

  testWidgets('foreign article has no delete action', (tester) async {
    final repository = _Repository(_article(owner: 'someone-else'));
    final router = await _open(tester, repository);
    expect(find.bySemanticsLabel('Удалить статью'), findsNothing);
    expect(repository.deletes, 0);
    await _close(tester, router);
  });

  testWidgets('cancel preserves article and sends no delete request', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(434, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _Repository(_article());
    final router = await _open(tester, repository);
    await _prompt(tester);
    expect(repository.deletes, 0);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(repository.deletes, 0);
    expect(find.text('Пешком к морю'), findsOneWidget);
    expect(find.bySemanticsLabel('Удалить статью'), findsOneWidget);
    await _close(tester, router);
  });

  testWidgets('successful delete returns to preceding screen', (tester) async {
    final repository = _Repository(_article());
    final router = await _open(tester, repository);
    await _prompt(tester);
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(repository.deletes, 1);
    expect(repository.deleted, isTrue);
    expect(find.byType(ArticleDetailsScreen), findsNothing);
    expect(find.text('Открыть статью'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester, router);
  });

  testWidgets('standalone article returns to profile after delete', (
    tester,
  ) async {
    final repository = _Repository(_article());
    final router = await _open(tester, repository, standalone: true);
    await _prompt(tester);
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(repository.deletes, 1);
    expect(find.text('Профиль после удаления'), findsOneWidget);
    expect(find.byType(ArticleDetailsScreen), findsNothing);
    await _close(tester, router);
  });

  testWidgets('failure keeps article and permits a successful retry', (
    tester,
  ) async {
    final repository = _Repository(_article())
      ..onDelete = () async => throw const NetworkFailure('Нет соединения');
    final router = await _open(tester, repository);
    await _prompt(tester);
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(repository.deletes, 1);
    expect(repository.deleted, isFalse);
    expect(find.text('Пешком к морю'), findsOneWidget);
    expect(find.text('Нет соединения'), findsOneWidget);
    expect(find.bySemanticsLabel('Удалить статью'), findsOneWidget);
    repository.onDelete = null;
    await _prompt(tester);
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(repository.deletes, 2);
    expect(repository.deleted, isTrue);
    expect(find.text('Открыть статью'), findsOneWidget);
    await _close(tester, router);
  });

  testWidgets('pending deletion rejects additional taps and edit action', (
    tester,
  ) async {
    final completion = Completer<void>();
    final repository = _Repository(_article())
      ..onDelete = () => completion.future;
    final router = await _open(tester, repository);
    await _prompt(tester);
    await tester.tap(find.text('Удалить'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.deletes, 1);
    await tester.tap(find.bySemanticsLabel('Удаление статьи'));
    await tester.tap(find.bySemanticsLabel('Редактировать статью'));
    await tester.pump();
    expect(repository.deletes, 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Пешком к морю'), findsOneWidget);
    completion.complete();
    await tester.pumpAndSettle();
    expect(repository.deletes, 1);
    expect(find.text('Открыть статью'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester, router);
  });

  testWidgets('signing out during confirmation sends no delete request', (
    tester,
  ) async {
    final repository = _Repository(_article());
    final router = await _open(tester, repository);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ArticleDetailsScreen)),
      listen: false,
    );
    await _prompt(tester);
    await container.read(sessionProvider.notifier).clearSession();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(repository.deletes, 0);
    expect(repository.deleted, isFalse);
    expect(find.bySemanticsLabel('Удалить статью'), findsNothing);
    await _close(tester, router);
  });

  testWidgets(
    'delete completion does not pop another screen opened while pending',
    (tester) async {
      final completion = Completer<void>();
      final repository = _Repository(_article())
        ..onDelete = () => completion.future;
      final router = await _open(tester, repository);
      await _prompt(tester);
      await tester.tap(find.text('Удалить'));
      await tester.pump();
      unawaited(router.push('/profile'));
      await tester.pump(const Duration(milliseconds: 500));
      completion.complete();
      await tester.pumpAndSettle();
      expect(repository.deleted, isTrue);
      expect(find.text('Профиль после удаления'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _close(tester, router);
    },
  );

  testWidgets(
    'deletion removes cached article from home own saved and author feeds',
    (tester) async {
      final repository = _Repository(_article());
      final router = await _open(tester, repository);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ArticleDetailsScreen)),
        listen: false,
      );
      final viewer = container.read(homeArticlesViewerProvider);
      final providers = [
        homeArticlesProvider(viewer),
        myArticlesProvider,
        savedArticlesProvider,
        articlesByAuthorProvider('mock-user'),
      ];
      final subscriptions = [
        for (final provider in providers) container.listen(provider, (_, _) {}),
      ];
      for (final provider in providers) {
        expect((await container.read(provider.future)).total, 1);
      }
      await _prompt(tester);
      await tester.tap(find.text('Удалить'));
      await tester.pumpAndSettle();
      for (final provider in providers) {
        expect((await container.read(provider.future)).items, isEmpty);
      }
      expect(container.read(articleContentRevisionProvider), 1);
      for (final subscription in subscriptions) {
        subscription.close();
      }
      await _close(tester, router);
    },
  );

  testWidgets(
    'capture article deletion review',
    (tester) async {
      const suffix = String.fromEnvironment(
        'CAPTURE_SUFFIX',
        defaultValue: 'after',
      );
      tester.view.physicalSize = const Size(786, 1704);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _Repository(_article());
      final router = await _open(tester, repository);
      await _capture(tester, 'article-$suffix');
      if (suffix == 'after') {
        await _prompt(tester);
        await _capture(tester, 'article-confirmation-after');
        await tester.tap(find.text('Отмена'));
        await tester.pumpAndSettle();
      }
      expect(repository.deletes, 0);
      await _close(tester, router);
    },
    skip: !const bool.fromEnvironment('CAPTURE_ARTICLE_REVIEW'),
  );
}
