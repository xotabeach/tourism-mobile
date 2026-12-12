import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:tourism_mobile/core/config/app_config.dart';
import 'package:tourism_mobile/core/design/app_colors.dart';
import 'package:tourism_mobile/core/design/app_spacing.dart';
import 'package:tourism_mobile/core/design/app_typography.dart';
import 'package:tourism_mobile/core/design/components/app_async_error.dart';
import 'package:tourism_mobile/core/design/components/app_notice.dart';
import 'package:tourism_mobile/core/design/components/app_skeleton.dart';
import 'package:tourism_mobile/core/errors/app_failure.dart';
import 'package:tourism_mobile/core/theme/app_images.dart';
import 'package:tourism_mobile/features/articles/application/articles_providers.dart';
import 'package:tourism_mobile/features/articles/domain/article.dart';
import 'package:tourism_mobile/features/articles/presentation/article_comments_section.dart';
import 'package:tourism_mobile/features/articles/presentation/widgets/article_block_view.dart';
import 'package:tourism_mobile/features/articles/presentation/widgets/article_card.dart';
import 'package:tourism_mobile/features/articles/presentation/widgets/article_images.dart';
import 'package:tourism_mobile/features/articles/presentation/widgets/tag_chip_picker.dart';
import 'package:tourism_mobile/features/companions/presentation/user_avatar.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';
import 'package:tourism_mobile/features/places/application/places_providers.dart';
import 'package:tourism_mobile/features/profile/application/profile_providers.dart';
import 'package:tourism_mobile/features/profile/presentation/user_content_list_screen.dart';
import 'package:tourism_mobile/features/routes/application/routes_providers.dart';
import 'package:tourism_mobile/routing/app_router.dart';

typedef _ReactionKey = ({String articleId, bool isLike});

final _reactionPendingProvider = StateProvider.autoDispose
    .family<bool, _ReactionKey>((ref, _) {
      ref.watch(homeArticlesViewerProvider);
      return false;
    });

class ArticleDetailsScreen extends ConsumerStatefulWidget {
  const ArticleDetailsScreen({
    required this.articleId,
    this.focusCommentId,
    super.key,
  });

  static const routePath = '/articles/:id';

  final String articleId;

  /// A comment to scroll to and light up: a notification about it
  /// (FRONTEND-74).
  final String? focusCommentId;

  @override
  ConsumerState<ArticleDetailsScreen> createState() =>
      _ArticleDetailsScreenState();
}

class _ArticleDetailsScreenState extends ConsumerState<ArticleDetailsScreen> {
  bool _deleteBusy = false;

  Future<void> _deleteArticle(Article article) async {
    if (_deleteBusy) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final viewer = container.read(homeArticlesViewerProvider);
    if (!viewer.isAuthenticated || viewer.userId != article.authorUserId) {
      return;
    }
    final repository = container.read(articlesRepositoryProvider);
    final articleRoute = ModalRoute.of(context);
    setState(() => _deleteBusy = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Удалить статью?'),
          content: const Text(
            'Статья исчезнет из профиля и ленты. Отменить удаление в приложении нельзя.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Удалить'),
            ),
          ],
        ),
      );
      if (confirmed != true ||
          !mounted ||
          container.read(homeArticlesViewerProvider) != viewer) {
        return;
      }
      await repository.deleteArticle(article.id);
      if (container.read(homeArticlesViewerProvider) != viewer) return;
      if (mounted && articleRoute?.isCurrent == true) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/profile');
        }
      }
      invalidateDeletedArticle(container, article);
      container.invalidate(publicProfileProvider(article.authorUserId));
      container.invalidate(userAllArticlesProvider(article.authorUserId));
    } on AppFailure catch (error) {
      if (mounted && container.read(homeArticlesViewerProvider) == viewer) {
        showAppNotice(context, error.message);
      }
    } on Object {
      if (mounted && container.read(homeArticlesViewerProvider) == viewer) {
        showAppNotice(
          context,
          'Не удалось удалить статью. Попробуйте ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _deleteBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final articleId = widget.articleId;
    final viewer = ref.watch(homeArticlesViewerProvider);
    final request = (articleId: articleId, viewer: viewer);
    final articleAsync = ref.watch(articleDetailsProvider(request));
    final container = ProviderScope.containerOf(context, listen: false);
    final selfUserId = ref.watch(sessionProvider).userId;
    final article = articleAsync.valueOrNull;
    final canEdit =
        viewer.isAuthenticated &&
        article != null &&
        selfUserId != null &&
        selfUserId == article.authorUserId &&
        article.status != ArticleStatus.deleted;

    return Scaffold(
      backgroundColor: AppColors.pageSurface,
      appBar: AppBar(
        backgroundColor: AppColors.pageSurface,
        elevation: 0,
        centerTitle: true,
        titleSpacing: 0,
        // Вордмарк вместо заголовка и круглые кнопки по краям — по макету
        // дизайнера (КрымТрип-8). Во время загрузки под вордмарком пусто,
        // и без него экран со скелетом читался как серый прямоугольник.
        title: const _HeaderWordmark(),
        leadingWidth: 60,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: _RoundHeaderButton(
            icon: Icons.arrow_back_rounded,
            semanticLabel: 'Назад',
            onTap: () => context.pop(),
          ),
        ),
        actions: [
          if (canEdit)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: _RoundHeaderButton(
                icon: Icons.edit_outlined,
                semanticLabel: 'Редактировать статью',
                onTap: _deleteBusy
                    ? null
                    : () => unawaited(
                        context.pushNamed(
                          AppRouteNames.articleEditor,
                          queryParameters: {'articleId': articleId},
                        ),
                      ),
              ),
            ),
          if (canEdit)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: _RoundHeaderButton(
                icon: Icons.delete_outline_rounded,
                semanticLabel: _deleteBusy
                    ? 'Удаление статьи'
                    : 'Удалить статью',
                busy: _deleteBusy,
                onTap: _deleteBusy
                    ? null
                    : () => unawaited(_deleteArticle(article)),
              ),
            )
          else
            const SizedBox(width: 60),
        ],
      ),
      body: articleAsync.when(
        loading: () => const _ArticleLoadingSkeleton(),
        error: (_, _) => AppAsyncErrorView(
          message: 'Не удалось загрузить статью',
          onRetry: () => invalidateArticleDetails(container, request),
        ),
        data: (article) => RefreshIndicator(
          // Лайки, просмотры и комментарии живут своей жизнью, пока статья
          // открыта, — потянуть вниз должно обновлять их все.
          onRefresh: () async {
            final likes = articleLikeOverlayProvider(articleId);
            final bookmarks = articleSavedOverlayProvider(articleId);
            final likePending = _reactionPendingProvider((
              articleId: articleId,
              isLike: true,
            ));
            final bookmarkPending = _reactionPendingProvider((
              articleId: articleId,
              isLike: false,
            ));
            final previousLike = container.read(likes);
            final previousBookmark = container.read(bookmarks);
            final couldSyncLike = !container.read(likePending);
            final couldSyncBookmark = !container.read(bookmarkPending);
            invalidateArticleDetails(container, request, includeSections: true);
            try {
              final fresh = await container.read(
                articleDetailsProvider(request).future,
              );
              if (!context.mounted ||
                  container.read(homeArticlesViewerProvider) != viewer) {
                return;
              }
              if (couldSyncLike &&
                  !container.read(likePending) &&
                  identical(container.read(likes), previousLike)) {
                container.read(likes.notifier).state = ArticleLikeStatus(
                  likedByMe: fresh.likedByMe,
                  likeCount: fresh.likeCount,
                );
              }
              if (couldSyncBookmark &&
                  !container.read(bookmarkPending) &&
                  container.read(bookmarks) == previousBookmark) {
                container.read(bookmarks.notifier).state = fresh.savedByMe;
              }
            } on Object {
              // The provider renders its error instead of throwing from the
              // pull-to-refresh gesture's asynchronous callback.
            }
          },
          child: _ArticleBody(
            key: ValueKey(request),
            article: article,
            focusCommentId: widget.focusCommentId,
          ),
        ),
      ),
    );
  }
}

class _ArticleLoadingSkeleton extends StatelessWidget {
  const _ArticleLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AppShimmer(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: AppSpacing.page),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSkeleton(width: double.infinity, height: 200, borderRadius: 16),
            SizedBox(height: 16),
            AppSkeleton(width: 220, height: 24, borderRadius: 8),
            SizedBox(height: 12),
            AppSkeleton(width: double.infinity, height: 80, borderRadius: 8),
          ],
        ),
      ),
    );
  }
}

class _ArticleBody extends ConsumerWidget {
  const _ArticleBody({super.key, required this.article, this.focusCommentId});

  final Article article;
  final String? focusCommentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    final selfUserId = ref.watch(sessionProvider).userId;
    final isOwner = selfUserId != null && selfUserId == article.authorUserId;

    // Тап по любому месту вне поля и протяжка списка убирают клавиатуру:
    // в комментариях её нельзя было закрыть — на экране нет кнопки «Готово»,
    // а системная «назад» уводила со статьи (жалоба 2026-09-04).
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        // Comments sit at the very end; a lazy list would not build the one
        // to scroll to, so with a comment to show everything is laid out.
        scrollCacheExtent: focusCommentId == null
            ? null
            : const ScrollCacheExtent.pixels(100000),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          0,
          AppSpacing.page,
          AppSpacing.shellBottomContent,
        ),
        children: [
          // Порядок по макету дизайнера: сначала кто и когда написал, потом
          // реакции, и только затем — о чём статья. Обложка отдельной
          // картинкой сверху больше не выводится: на макете первое
          // изображение живёт внутри текста, как обычный блок.
          _AuthorRow(
            name: article.authorDisplayName,
            avatarUrl: article.authorAvatarUrl,
            userId: article.authorUserId,
            beanKind: article.authorBeanKind,
            beanHat: article.authorBeanHat,
            date: article.publishedAt ?? article.createdAt,
            readingTimeMinutes: article.readingTimeMinutes,
            rankTitle: article.authorRankTitle,
            config: config,
            onTap: () => _openAuthor(context, ref, article.authorUserId),
          ),
          const SizedBox(height: 12),
          _ReactionsPanel(article: article),
          const SizedBox(height: 18),
          Text(
            article.title,
            style: AppTypography.routeTitle.copyWith(
              fontSize: 22,
              color: AppColors.primaryInk,
            ),
          ),
          if (article.tags.isNotEmpty) ...[
            const SizedBox(height: 12),
            TagChipPicker.display(tags: article.tags),
          ],
          if (isOwner) ...[
            const SizedBox(height: 12),
            _OwnerArticleStatusBanner(
              status: article.status,
              articleId: article.id,
              note: article.moderatorNote,
            ),
          ],
          const SizedBox(height: 20),
          for (final block in article.sortedBlocks) ...[
            ArticleBlockView(block: block, config: config),
            const SizedBox(height: 16),
          ],
          if (article.relatedRouteId case final routeId?) ...[
            const SizedBox(height: 4),
            _RelatedEntityCard(routeId: routeId),
            const SizedBox(height: 24),
          ] else if (article.relatedPlaceId case final placeId?) ...[
            // Привязка к месту раньше нигде не показывалась: автор её
            // выбирал в редакторе, а читатель об этом не узнавал.
            const SizedBox(height: 4),
            _RelatedEntityCard(placeId: placeId),
            const SizedBox(height: 24),
          ],
          _RelatedArticlesSection(articleId: article.id),
          const Divider(height: 1, color: Color(0xFFEDEDEE)),
          const SizedBox(height: 20),
          ArticleCommentsSection(
            articleId: article.id,
            focusCommentId: focusCommentId,
          ),
        ],
      ),
    );
  }

  void _openAuthor(BuildContext context, WidgetRef ref, String authorUserId) {
    final session = ref.read(sessionProvider);
    if (session.userId == authorUserId) {
      context.goNamed(AppRouteNames.profile);
    } else {
      // Standalone-вариант профиля: он на корневом навигаторе, поэтому
      // статья остаётся под ним и возврат ведёт в неё. Push в маршрут ветки
      // таба отсюда роняет Navigator на дублирующихся ключах страниц
      // ('!keyReservation.contains(key)') и оставляет пустой экран
      // (2026-09-03). См. _RelatedRouteCard.
      unawaited(
        context.pushNamed(
          AppRouteNames.userProfileStandalone,
          pathParameters: {'userId': authorUserId},
        ),
      );
    }
  }
}

class _AuthorRow extends StatelessWidget {
  const _AuthorRow({
    required this.name,
    required this.avatarUrl,
    required this.date,
    required this.readingTimeMinutes,
    required this.config,
    required this.onTap,
    this.rankTitle,
    this.userId,
    this.beanKind,
    this.beanHat,
  });

  final String name;
  final String? avatarUrl;

  /// The author and their character, drawn without a picture (FRONTEND-97).
  final String? userId;
  final String? beanKind;
  final String? beanHat;
  final DateTime date;
  final int readingTimeMinutes;

  /// Звание автора под именем — как на макете дизайнера.
  final String? rankTitle;
  final AppConfig config;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        children: [
          if ((avatarUrl ?? '').isEmpty)
            UserAvatar(
              userId: userId,
              avatarUrl: null,
              beanKind: beanKind,
              beanHat: beanHat,
              size: 36,
            )
          else
            CircleAvatar(
              radius: 18,
              backgroundImage: AppImages.imageProvider(
                resolvedUrl: AppImages.resolveMediaUrl(config, avatarUrl),
              ),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.rubik,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryInk,
                  ),
                ),
                if (rankTitle != null && rankTitle!.isNotEmpty)
                  Text(
                    rankTitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppFonts.rubik,
                      fontSize: 11,
                      color: AppColors.secondaryInk,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Дата и время чтения — правым столбиком, как на макете: слева
          // «кто», справа «когда и насколько долго».
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _formatDate(date),
                style: const TextStyle(
                  fontFamily: AppFonts.rubik,
                  fontSize: 12,
                  color: AppColors.primaryInk,
                ),
              ),
              Text(
                '$readingTimeMinutes ${_minutesWord(readingTimeMinutes)} чтения',
                style: const TextStyle(
                  fontFamily: AppFonts.rubik,
                  fontSize: 12,
                  color: AppColors.secondaryInk,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _formatDate(DateTime date) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    const months = [
      'янв',
      'фев',
      'мар',
      'апр',
      'мая',
      'июн',
      'июл',
      'авг',
      'сен',
      'окт',
      'ноя',
      'дек',
    ];
    return '$day ${months[local.month - 1]} ${local.year}';
  }

  static String _minutesWord(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) {
      return 'минута';
    }
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'минуты';
    }
    return 'минут';
  }
}

/// Like (tap = optimistic toggle) + view count (display-only). The like
/// state is a thin overlay on top of the fetched [Article] rather than an
/// `AsyncNotifier` + invalidate-refetch — a like should flip the instant
/// it's tapped, not wait on a round trip.
class _ReactionsPanel extends ConsumerWidget {
  const _ReactionsPanel({required this.article});

  final Article article;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overlay = ref.watch(articleLikeOverlayProvider(article.id));
    final pending = ref.watch(
      _reactionPendingProvider((articleId: article.id, isLike: true)),
    );
    final likeCount = overlay?.likeCount ?? article.likeCount;
    final likedByMe = overlay?.likedByMe ?? article.likedByMe;
    // Лайкать можно только опубликованную статью: на всё остальное бэкенд
    // отвечает 404 (`set_article_like`). Автор открывает свою статью на
    // модерации и видит ту же панель — тап приводил к ошибке вместо ответа
    // на вопрос «а что вообще происходит с моей статьёй» (баг 2026-09-03).
    final canLike = article.status == ArticleStatus.published;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.elevatedSurface,
        border: Border.all(color: const Color(0xFFEDEDEE)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: canLike && !pending
                ? () => unawaited(_toggleLike(context, ref, likedByMe))
                : null,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    likedByMe
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 20,
                    // На скрине дизайнера контур сердца синий и до лайка —
                    // это приглашение нажать, а не состояние «уже нравится».
                    color: canLike
                        ? AppColors.accentBlue
                        : AppColors.secondaryInk,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$likeCount',
                    style: TextStyle(
                      fontFamily: AppFonts.rubik,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: canLike
                          ? AppColors.primaryInk
                          : AppColors.secondaryInk,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Вертикальная черта между лайком и просмотрами — по макету
          // дизайнера; голый отступ читался как одна слитная группа цифр.
          Container(
            width: 1,
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: const Color(0xFFE8E8EA),
          ),
          const Icon(
            Icons.visibility_outlined,
            size: 18,
            color: AppColors.secondaryInk,
          ),
          const SizedBox(width: 6),
          Text(
            '${article.viewCount}',
            style: const TextStyle(
              fontFamily: AppFonts.rubik,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.secondaryInk,
            ),
          ),
          const Spacer(),
          _SaveButton(article: article),
        ],
      ),
    );
  }

  Future<void> _toggleLike(
    BuildContext context,
    WidgetRef ref,
    bool currentlyLiked,
  ) async {
    final session = ref.read(sessionProvider);
    if (!session.isAuthenticated) {
      unawaited(context.pushNamed(AppRouteNames.authIdentity));
      return;
    }
    final overlayNotifier = ref.read(
      articleLikeOverlayProvider(article.id).notifier,
    );
    final viewer = ref.read(homeArticlesViewerProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    bool stillCurrent() =>
        overlayNotifier.mounted &&
        container.read(homeArticlesViewerProvider) == viewer;
    final pending = ref.read(
      _reactionPendingProvider((articleId: article.id, isLike: true)).notifier,
    );
    if (pending.state) return;
    pending.state = true;
    final previous = overlayNotifier.state;
    final optimisticCount = currentlyLiked
        ? (overlayNotifier.state?.likeCount ?? article.likeCount) - 1
        : (overlayNotifier.state?.likeCount ?? article.likeCount) + 1;
    overlayNotifier.state = ArticleLikeStatus(
      likeCount: optimisticCount,
      likedByMe: !currentlyLiked,
    );
    try {
      final result = await ref
          .read(articlesRepositoryProvider)
          .setLike(article.id, liked: !currentlyLiked);
      if (!stillCurrent()) return;
      overlayNotifier.state = result;
      invalidateArticleDetails(container, (
        articleId: article.id,
        viewer: viewer,
      ));
    } on AppFailure catch (error) {
      if (!stillCurrent()) return;
      overlayNotifier.state = previous;
      if (context.mounted) showAppNotice(context, error.message);
    } on Object {
      if (!stillCurrent()) return;
      overlayNotifier.state = previous;
      if (context.mounted) {
        showAppNotice(context, 'Не удалось поставить лайк');
      }
    } finally {
      if (pending.mounted) pending.state = false;
    }
  }
}

/// Bookmark toggle — same optimistic overlay idea as the like, but private
/// and without a counter, so it only tracks one boolean.
class _SaveButton extends ConsumerWidget {
  const _SaveButton({required this.article});

  final Article article;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overlay = ref.watch(articleSavedOverlayProvider(article.id));
    final pending = ref.watch(
      _reactionPendingProvider((articleId: article.id, isLike: false)),
    );
    final saved = overlay ?? article.savedByMe;
    return Semantics(
      button: true,
      selected: saved,
      label: saved ? 'Убрать из сохранённых' : 'Сохранить статью',
      child: InkWell(
        onTap: pending ? null : () => unawaited(_toggle(context, ref, saved)),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
            size: 21,
            color: AppColors.accentBlue,
          ),
        ),
      ),
    );
  }

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    bool currentlySaved,
  ) async {
    final session = ref.read(sessionProvider);
    if (!session.isAuthenticated) {
      unawaited(context.pushNamed(AppRouteNames.authIdentity));
      return;
    }
    final overlayNotifier = ref.read(
      articleSavedOverlayProvider(article.id).notifier,
    );
    final viewer = ref.read(homeArticlesViewerProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    bool stillCurrent() =>
        overlayNotifier.mounted &&
        container.read(homeArticlesViewerProvider) == viewer;
    final pending = ref.read(
      _reactionPendingProvider((articleId: article.id, isLike: false)).notifier,
    );
    if (pending.state) return;
    pending.state = true;
    final previous = overlayNotifier.state;
    overlayNotifier.state = !currentlySaved;
    try {
      final result = await ref
          .read(articlesRepositoryProvider)
          .setSaved(article.id, saved: !currentlySaved);
      if (container.read(homeArticlesViewerProvider) != viewer) return;
      container.invalidate(savedArticlesProvider);
      if (overlayNotifier.mounted) overlayNotifier.state = result;
      invalidateArticleDetails(container, (
        articleId: article.id,
        viewer: viewer,
      ));
      if (context.mounted) {
        showAppNotice(
          context,
          result ? 'Статья сохранена' : 'Статья убрана из сохранённых',
        );
      }
    } on AppFailure catch (error) {
      if (!stillCurrent()) return;
      overlayNotifier.state = previous;
      if (context.mounted) {
        showAppNotice(context, error.message);
      }
    } on Object {
      if (!stillCurrent()) return;
      overlayNotifier.state = previous;
      if (context.mounted) {
        showAppNotice(context, 'Не удалось сохранить статью');
      }
    } finally {
      if (pending.mounted) pending.state = false;
    }
  }
}

/// "Читайте также" — published articles sharing at least one tag.
class _RelatedArticlesSection extends ConsumerWidget {
  const _RelatedArticlesSection({required this.articleId});

  final String articleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewer = ref.watch(homeArticlesViewerProvider);
    final page = ref.watch(
      articleRelatedProvider((articleId: articleId, viewer: viewer)),
    );
    final related = page.valueOrNull?.items;
    if (page.isLoading && page.valueOrNull == null) {
      // Заголовок не рисуем: пока неизвестно, есть ли вообще похожие статьи,
      // «Читайте также» над пустотой обещает то, чего может не оказаться.
      return const Padding(
        padding: EdgeInsets.only(bottom: 24),
        child: SizedBox(
          height: 320,
          child: ArticleCardSkeleton(width: 290, height: 320),
        ),
      );
    }
    if (related == null || related.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Читайте также', style: AppTypography.sectionTitle),
          const SizedBox(height: 12),
          SizedBox(
            height: 320,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: related.length,
              separatorBuilder: (context, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) =>
                  ArticleCard(article: related[index], width: 290, height: 320),
            ),
          ),
        ],
      ),
    );
  }
}

class _OwnerArticleStatusBanner extends StatelessWidget {
  const _OwnerArticleStatusBanner({
    required this.status,
    required this.articleId,
    this.note,
  });

  final ArticleStatus status;
  final String articleId;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final (icon, label, description) = switch (status) {
      ArticleStatus.pendingReview => (
        Icons.schedule_rounded,
        'На модерации',
        'Статью проверяет команда модерации. Пока она видна только вам.',
      ),
      ArticleStatus.rejected => (
        Icons.info_outline_rounded,
        'Отклонена',
        note ?? 'Перед публикацией статье нужны исправления.',
      ),
      ArticleStatus.draft => (
        Icons.edit_note_rounded,
        'Черновик',
        'Виден только вам, пока вы не отправите его на модерацию.',
      ),
      ArticleStatus.published => (
        Icons.check_circle_outline_rounded,
        'Опубликована',
        'Правки отправят статью на повторную проверку — пока её не одобрят, '
            'читатели её не увидят.',
      ),
      ArticleStatus.deleted => (Icons.delete_outline_rounded, 'Удалена', ''),
    };
    return Container(
      key: const ValueKey('article-owner-status'),
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.accentBlue.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accentBlue.withValues(alpha: 0.24)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.accentBlue, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      label,
                      style: AppTypography.chip.copyWith(
                        color: AppColors.primaryInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    // Править можно всё, кроме удалённой: бэкенд принимает
                    // черновик, отклонённую, ждущую проверки и уже
                    // опубликованную (последняя вернётся на модерацию).
                    if (status != ArticleStatus.deleted)
                      TextButton(
                        onPressed: () => unawaited(
                          context.pushNamed(
                            AppRouteNames.articleEditor,
                            queryParameters: {'articleId': articleId},
                          ),
                        ),
                        child: const Text('Редактировать'),
                      ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    description,
                    style: AppTypography.routeMetadata.copyWith(
                      color: AppColors.secondaryInk,
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Карточка привязки внизу статьи: обложка, название и подпись — со скрина
/// «Страница блога». До этого здесь была одна строка «Статья о маршруте»
/// без самого маршрута, и понять, куда ведёт стрелка, было нельзя.
class _RelatedEntityCard extends ConsumerWidget {
  const _RelatedEntityCard({this.routeId, this.placeId})
    : assert(
        (routeId == null) != (placeId == null),
        'карточка привязана либо к маршруту, либо к месту',
      );

  final String? routeId;
  final String? placeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    final isRoute = routeId != null;
    final (String? name, String? coverUrl) = isRoute
        ? switch (ref.watch(routeDetailProvider(routeId!))) {
            AsyncData(:final value) => (value.name, value.coverImageUrl),
            _ => (null, null),
          }
        : switch (ref.watch(placeDetailProvider(placeId!))) {
            AsyncData(:final value) => (value.name, value.coverImageUrl),
            _ => (null, null),
          };
    final subtitle = isRoute ? 'Статья о маршруте' : 'Статья о месте';

    return Material(
      color: AppColors.elevatedSurface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        // Standalone-варианты деталей: они объявлены на корневом навигаторе,
        // поэтому статья остаётся под ними и возврат ведёт обратно в неё.
        // Push в маршрут ветки таба отсюда роняет Navigator и даёт пустой
        // экран (баг 2026-09-03).
        onTap: () => unawaited(
          isRoute
              ? context.pushNamed(
                  AppRouteNames.routeDetailsStandalone,
                  pathParameters: {'id': routeId!},
                )
              : context.pushNamed(
                  AppRouteNames.placeDetailsStandalone,
                  pathParameters: {'id': placeId!},
                ),
        ),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFEDEDEE)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox.square(
                    dimension: 48,
                    child: name == null
                        ? const ColoredBox(
                            color: AppColors.controlSurface,
                            child: Icon(
                              Icons.route_outlined,
                              size: 20,
                              color: AppColors.secondaryInk,
                            ),
                          )
                        : Image(
                            image: articleImageProvider(
                              config: config,
                              url: coverUrl,
                              fallbackSeed: routeId ?? placeId!,
                            ),
                            fit: BoxFit.cover,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Пока название едет, карточка показывает только
                      // подпись — прыжка высоты нет, строка одна и та же.
                      if (name != null)
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.settingsRowTitle.copyWith(
                            fontSize: 15,
                          ),
                        ),
                      Text(
                        subtitle,
                        style: AppTypography.settingsRowSubtitle.copyWith(
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.secondaryInk,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Серый вордмарк в шапке — как на макете: экран статьи не подписывается
/// её заголовком, заголовок живёт в теле.
class _HeaderWordmark extends StatelessWidget {
  const _HeaderWordmark();

  @override
  Widget build(BuildContext context) {
    return Text(
      'КРЫМТРИП',
      style: AppTypography.chip.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 3.3,
        color: const Color(0xFFB8B9BD),
      ),
    );
  }
}

/// Круглая тёмная кнопка в шапке.
class _RoundHeaderButton extends StatelessWidget {
  const _RoundHeaderButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: semanticLabel,
      child: Material(
        color: AppColors.primaryInk,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: busy
                ? const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                  )
                : Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}
