import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tourism_mobile/core/config/app_config.dart';
import 'package:tourism_mobile/core/design/app_colors.dart';
import 'package:tourism_mobile/core/design/app_expert_style.dart';
import 'package:tourism_mobile/core/design/app_iconography.dart';
import 'package:tourism_mobile/core/design/app_motion.dart';
import 'package:tourism_mobile/core/design/app_radii.dart';
import 'package:tourism_mobile/core/design/app_shadows.dart';
import 'package:tourism_mobile/core/design/app_spacing.dart';
import 'package:tourism_mobile/core/design/app_typography.dart';
import 'package:tourism_mobile/core/design/components/app_controls.dart';
import 'package:tourism_mobile/core/design/components/app_favorite_icon.dart';
import 'package:tourism_mobile/core/design/components/app_glass.dart';
import 'package:tourism_mobile/core/design/components/app_notice.dart';
import 'package:tourism_mobile/core/design/components/catalog_badge.dart';
import 'package:tourism_mobile/core/format/rating_format.dart';
import 'package:tourism_mobile/core/haptics/app_haptics.dart';
import 'package:tourism_mobile/core/theme/app_images.dart';
import 'package:tourism_mobile/features/companions/presentation/user_avatar.dart';
import 'package:tourism_mobile/features/favorites/application/favorites_provider.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';
import 'package:tourism_mobile/features/routes/domain/route.dart';
import 'package:tourism_mobile/features/routes/presentation/widgets/coauthor_avatars.dart';
import 'package:tourism_mobile/routing/app_router.dart';

enum RouteCardVariant { list, deck }

const _listCardRadius = 24.0;

int difficultyBolts(String? difficulty) {
  return switch (difficulty) {
    'easy' => 2,
    'moderate' => 3,
    'hard' => 4,
    'extreme' => 5,
    'expert' => 5,
    _ => 2,
  };
}

String difficultyLabel(String? difficulty) {
  return switch (difficulty) {
    'easy' => 'Лёгкий',
    'moderate' => 'Средний',
    'hard' => 'Сложный',
    'extreme' => 'Очень сложный',
    'expert' => 'Экстрим',
    _ => 'Маршрут',
  };
}

/// Words for a route's level 1..5 (spec 17, section 1).
String routeDifficultyLabel(int level) => switch (level) {
  1 => 'Прогулка',
  2 => 'Лёгкий',
  3 => 'Средний',
  4 => 'Сложный',
  _ => 'Экстрим',
};

/// The card's difficulty word; «Маршрут» when the route has none.
String routeDifficultyText(RouteSummary route) => route.hasDifficulty
    ? routeDifficultyLabel(route.shownDifficulty)
    : 'Маршрут';

String transportLabel(String? mode) {
  return switch (mode) {
    'walk' || 'foot' || 'hiking' => 'Пешком',
    'car' => 'На авто',
    'bike' => 'Вело',
    'public_transport' => 'Транспорт',
    _ => 'Маршрут',
  };
}

/// Chips describing a route, built from data the backend actually sends.
///
/// Order is by how much it narrows a choice: transport and difficulty apply
/// to every route, the audience flags only to some, season last since most
/// routes are year-round and the label adds little. Callers normally show
/// the first three.
///
/// There is deliberately no thematic chip («Горы», «Море»): routes carry no
/// categories of their own, so one would have to be derived from the stops'
/// place categories — a separate change, not a label.
List<String> routeTagLabels(RouteSummary route) {
  final season = seasonalityLabel(route.seasonality);
  return [
    transportLabel(route.transportMode),
    routeDifficultyText(route),
    if (route.suitableForChildren ?? false) 'С детьми',
    if (route.petsAllowed ?? false) 'С питомцем',
    ?season,
  ];
}

/// «Популярное» and «Выбор редакции» (spec 19).
String? routeBadgeLabel(String? badge) {
  return switch (badge) {
    'popular' => 'Популярное',
    'editors_choice' => 'Выбор редакции',
    _ => null,
  };
}

/// `null` when the season list says nothing useful (empty, or so broad it
/// is not worth a chip).
String? seasonalityLabel(List<String> seasonality) {
  if (seasonality.isEmpty) {
    return null;
  }
  const names = {
    'winter': 'Зимой',
    'spring': 'Весной',
    'summer': 'Летом',
    'autumn': 'Осенью',
    'fall': 'Осенью',
    'all_year': 'Круглый год',
    'year_round': 'Круглый год',
  };
  final mapped = seasonality
      .map((value) => names[value.trim().toLowerCase()])
      .nonNulls
      .toSet();
  if (mapped.isEmpty) {
    return null;
  }
  // Every season listed separately means the same thing as year-round.
  if (mapped.length >= 4 || mapped.contains('Круглый год')) {
    return 'Круглый год';
  }
  return mapped.join(' / ');
}

/// Line under the author's name on a route card.
///
/// Editorial routes have no owning user and therefore no travel rank, so
/// they show how the route is travelled instead.
String authorSubtitle(RouteSummary route) {
  final rank = route.authorRankTitle?.trim();
  if (rank != null && rank.isNotEmpty) {
    return rank;
  }
  return transportLabel(route.transportMode);
}

String? routeStatusLabel(RouteSummary route) {
  return switch (route.publicationStatus) {
    'draft' => 'Черновик',
    'pending_review' => 'На модерации',
    'rejected' => 'Нужны правки',
    'published' when route.visibility != null && route.visibility != 'public' =>
      'Скрыт',
    // Still in the catalogue: the label is about the edit beside it.
    'published' => switch (route.revisionStatus) {
      'pending_review' => 'Правка на проверке',
      'rejected' => 'Правку вернули',
      'draft' => 'Правка не отправлена',
      _ => null,
    },
    _ => null,
  };
}

String formatDistanceKm(int? meters) {
  if (meters == null) {
    return '—';
  }
  final km = meters / 1000;
  final text = km >= 10 ? km.toStringAsFixed(0) : km.toStringAsFixed(1);
  return '$text км'.replaceAll('.', ',');
}

String routeLocality(RouteSummary route) {
  if (route.slug.contains('bakhchisaray') || route.slug.contains('chok-sary')) {
    return 'Бахчисарай';
  }
  if (route.slug.contains('south-coast') || route.slug.contains('ai-petri')) {
    return 'Ялта';
  }
  if (route.slug.contains('coast') || route.slug.contains('fiolent')) {
    return 'Фиолент';
  }
  return 'Крым';
}

/// Photo-first route card shared by list and swipe deck layouts.
class RouteHeroCard extends ConsumerWidget {
  const RouteHeroCard({
    required this.route,
    this.height = 304,
    this.tags = const [],
    this.interactive = true,
    this.variant = RouteCardVariant.list,
    this.visualProgress = 0,
    this.authorAvatarUrl,
    this.authorIsExpert,
    this.recommendationReason,
    this.matchPercent,
    this.matchPartial = false,
    this.matchNote,
    this.onFavoriteToggle,
    this.onEdit,
    super.key,
  });

  final RouteSummary route;
  final double height;
  final List<String> tags;
  final bool interactive;
  final RouteCardVariant variant;

  /// Absolute swipe progress used to fade card actions under a semantic overlay.
  final double visualProgress;

  /// Optional author avatar (resolved https / `file://`). Falls back to the
  /// current session avatar when the route author matches the signed-in user.
  final String? authorAvatarUrl;

  /// Optional context override (for profile-owned carousels). API-backed
  /// catalogs normally use [RouteSummary.authorIsExpert].
  final bool? authorIsExpert;

  /// Optional transparent explanation shown on recommendation cards.
  final String? recommendationReason;

  /// «Подходит на N%» for a route-match result, plus the one main reason it is
  /// not 100% ([matchNote]). Null on every other card, which stay unchanged.
  final int? matchPercent;

  /// The percent rests on part of the data («по части данных»).
  final bool matchPartial;
  final String? matchNote;

  /// Lets list owners coordinate a favorite change with their own removal
  /// animation. Other cards keep using [favoritesProvider] directly.
  final Future<void> Function()? onFavoriteToggle;

  /// Optional edit control for the owner's published-route carousel.
  final VoidCallback? onEdit;

  void _openAuthor(BuildContext context, WidgetRef ref) {
    final ownerId = route.ownerUserId;
    if (ownerId == null || ownerId.isEmpty) {
      return;
    }
    final session = ref.read(sessionProvider);
    if (session.userId != null && session.userId == ownerId) {
      context.goNamed(AppRouteNames.profile);
      return;
    }
    unawaited(
      context.pushNamed(
        AppRouteNames.userProfile,
        pathParameters: {'userId': ownerId},
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    final session = ref.watch(
      sessionProvider.select(
        (s) => (
          userId: s.userId,
          displayName: s.displayName,
          avatarUrl: s.avatarUrl,
        ),
      ),
    );
    final resolvedAuthorAvatar = authorAvatarUrl ?? route.authorAvatarUrl;
    final authorName = route.authorLabel ?? '';
    final sessionName = session.displayName?.trim() ?? '';
    final isOwnRoute =
        (route.ownerUserId != null && route.ownerUserId == session.userId) ||
        (resolvedAuthorAvatar != null) ||
        (sessionName.isNotEmpty &&
            (authorName == sessionName ||
                authorName.startsWith(sessionName.split(' ').first)));
    final authorPicture =
        resolvedAuthorAvatar ?? (isOwnRoute ? session.avatarUrl : null);
    final avatar = AppImages.avatarProvider(
      config: config,
      avatarUrl: authorPicture,
    );
    // A person without a picture shows their character (FRONTEND-97); an
    // editorial route has no person and keeps its picture.
    final ownerId = route.ownerUserId;
    final Widget? portrait = authorPicture != null && authorPicture.isNotEmpty
        ? null
        : ownerId != null && ownerId.isNotEmpty
        ? UserAvatar(
            userId: ownerId,
            avatarUrl: null,
            beanKind: route.authorBeanKind,
            beanHat: route.authorBeanHat,
            size: 37,
            own: ownerId == session.userId,
          )
        : const EditorialAvatar(size: 37);
    final canOpenAuthor =
        route.ownerUserId != null && route.ownerUserId!.isNotEmpty;
    final resolvedAuthorIsExpert = authorIsExpert ?? route.authorIsExpert;
    final card = RepaintBoundary(
      child: _RouteCardContent(
        key: ValueKey<String>('route-content-${route.id}'),
        route: route,
        config: config,
        height: height,
        tags: tags,
        variant: variant,
        visualProgress: visualProgress.clamp(0, 1),
        authorAvatar: avatar,
        authorPortrait: portrait,
        authorIsExpert: resolvedAuthorIsExpert,
        recommendationReason: recommendationReason,
        matchPercent: matchPercent,
        matchPartial: matchPartial,
        matchNote: matchNote,
        onAuthorTap: canOpenAuthor ? () => _openAuthor(context, ref) : null,
        onFavoriteToggle: onFavoriteToggle,
        onEdit: onEdit,
      ),
    );

    if (!interactive) {
      return card;
    }

    return AppPressableScale(
      borderRadius: variant == RouteCardVariant.list
          ? _listCardRadius
          : AppRadii.card,
      onTap: () => openRouteDetails(context, route.id, summary: route),
      child: card,
    );
  }
}

class _RouteCardContent extends StatefulWidget {
  const _RouteCardContent({
    super.key,
    required this.route,
    required this.config,
    required this.height,
    required this.tags,
    required this.variant,
    required this.visualProgress,
    required this.authorAvatar,
    required this.authorIsExpert,
    this.authorPortrait,
    this.recommendationReason,
    this.matchPercent,
    this.matchPartial = false,
    this.matchNote,
    this.onAuthorTap,
    this.onFavoriteToggle,
    this.onEdit,
  });

  final RouteSummary route;
  final AppConfig config;
  final double height;
  final List<String> tags;
  final RouteCardVariant variant;
  final double visualProgress;
  final ImageProvider authorAvatar;

  /// The author's character, in place of [authorAvatar] when they have no
  /// picture (FRONTEND-97).
  final Widget? authorPortrait;
  final bool authorIsExpert;
  final String? recommendationReason;
  final int? matchPercent;
  final bool matchPartial;
  final String? matchNote;
  final VoidCallback? onAuthorTap;
  final Future<void> Function()? onFavoriteToggle;
  final VoidCallback? onEdit;

  @override
  State<_RouteCardContent> createState() => _RouteCardContentState();
}

class _RouteCardContentState extends State<_RouteCardContent> {
  Widget? _cachedCover;
  double? _cachedDpr;

  RouteSummary get route => widget.route;
  AppConfig get config => widget.config;
  double get height => widget.height;
  List<String> get tags => widget.tags;
  RouteCardVariant get variant => widget.variant;
  double get visualProgress => widget.visualProgress;
  ImageProvider get authorAvatar => widget.authorAvatar;
  bool get authorIsExpert => widget.authorIsExpert;
  String? get recommendationReason => widget.recommendationReason;
  int? get matchPercent => widget.matchPercent;
  bool get matchPartial => widget.matchPartial;
  String? get matchNote => widget.matchNote;
  VoidCallback? get onAuthorTap => widget.onAuthorTap;
  Future<void> Function()? get onFavoriteToggle => widget.onFavoriteToggle;
  VoidCallback? get onEdit => widget.onEdit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (_cachedDpr != dpr) {
      _cachedDpr = dpr;
      _cachedCover = null;
    }
  }

  @override
  void didUpdateWidget(covariant _RouteCardContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.route.id != widget.route.id ||
        oldWidget.route.coverImageUrl != widget.route.coverImageUrl ||
        oldWidget.route.slug != widget.route.slug ||
        oldWidget.config.apiBaseUrl != widget.config.apiBaseUrl) {
      _cachedCover = null;
    }
  }

  Widget _cover() {
    return _cachedCover ??= KeyedSubtree(
      key: ValueKey<String>('route-cover-${route.id}'),
      child: AppImages.coverImage(
        config: config,
        coverImageUrl: route.coverImageUrl,
        fallbackSeed: route.slug,
        alignment: route.slug.contains('south-coast')
            ? const Alignment(-0.12, 0)
            : Alignment.center,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bolts = route.shownDifficulty;
    final compact = variant == RouteCardVariant.list;
    final chipTags = tags.isNotEmpty
        ? tags
        : compact
        ? routeTagLabels(route).where((label) => label != 'Маршрут')
        : routeTagLabels(route);
    final badgeLabel = routeBadgeLabel(route.badge);
    final actionOpacity = (1 - visualProgress * 1.35).clamp(0.0, 1.0);
    final radius = BorderRadius.circular(
      compact ? _listCardRadius : AppRadii.card,
    );
    final publiclyAvailable =
        route.publicationStatus == null ||
        (route.publicationStatus == 'published' &&
            (route.visibility == null || route.visibility == 'public'));

    return AppExpertFrame(
      isExpert: authorIsExpert,
      borderRadius: radius,
      child: ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _cover(),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: compact
                        ? const [Color(0x00222222), Color(0xCC222222)]
                        : const [
                            Color(0x45000000),
                            Color(0x00000000),
                            Color(0xBF000000),
                          ],
                    stops: compact ? null : const [0, 0.36, 1],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(compact ? 12 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (matchPercent != null) ...[
                      _MatchBadge(
                        percent: matchPercent!,
                        partial: matchPartial,
                        note: matchNote,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ] else if (recommendationReason != null) ...[
                      _RecommendationReason(label: recommendationReason!),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onAuthorTap,
                            child: Row(
                              crossAxisAlignment: compact
                                  ? CrossAxisAlignment.center
                                  : CrossAxisAlignment.start,
                              children: [
                                if (route.coauthors.isNotEmpty)
                                  CoauthorAvatars(
                                    people: [
                                      AvatarPerson(
                                        userId: route.ownerUserId,
                                        avatarUrl: route.authorAvatarUrl,
                                        beanKind: route.authorBeanKind,
                                        beanHat: route.authorBeanHat,
                                      ),
                                      for (final coauthor in route.coauthors)
                                        AvatarPerson(
                                          userId: coauthor.userId,
                                          avatarUrl: coauthor.avatarUrl,
                                          beanKind: coauthor.beanKind,
                                          beanHat: coauthor.beanHat,
                                        ),
                                    ],
                                  )
                                else
                                  SizedBox.square(
                                    dimension: compact
                                        ? 36
                                        : (authorIsExpert ? 41 : 40),
                                    child: Container(
                                      padding: EdgeInsets.all(
                                        authorIsExpert
                                            ? 2
                                            : (compact ? 1 : 1.5),
                                      ),
                                      decoration: BoxDecoration(
                                        color: authorIsExpert
                                            ? null
                                            : Colors.white.withValues(
                                                alpha: 0.9,
                                              ),
                                        gradient: authorIsExpert
                                            ? AppExpertStyle.gradient
                                            : null,
                                        shape: BoxShape.circle,
                                      ),
                                      child:
                                          widget.authorPortrait ??
                                          CircleAvatar(
                                            radius: 18.5,
                                            backgroundImage: authorAvatar,
                                          ),
                                    ),
                                  ),
                                SizedBox(width: compact ? 8 : 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              route.coauthors.isEmpty
                                                  ? route.authorLabel ??
                                                        'Никита'
                                                  : CoauthorAvatars.names(
                                                      route.authorLabel ?? '',
                                                      [
                                                        for (final c
                                                            in route.coauthors)
                                                          c.displayName,
                                                      ],
                                                    ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.chip
                                                  .copyWith(
                                                    fontSize: compact ? 13 : 15,
                                                    color: Colors.white,
                                                    fontWeight: compact
                                                        ? FontWeight.w400
                                                        : FontWeight.w600,
                                                    letterSpacing: compact
                                                        ? 0.5
                                                        : 0,
                                                  ),
                                            ),
                                          ),
                                          if (authorIsExpert) ...[
                                            const SizedBox(width: 7),
                                            const AppExpertBadge(compact: true),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        route.coauthors.isEmpty
                                            ? authorSubtitle(route)
                                            : compact
                                            ? 'Соавторство путешественников'
                                            : 'Маршрут в соавторстве',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.routeMetadata
                                            .copyWith(
                                              fontSize: compact ? 10 : 12,
                                              fontWeight: compact
                                                  ? FontWeight.w300
                                                  : FontWeight.w400,
                                              letterSpacing: compact ? 0.18 : 0,
                                              color: Colors.white.withValues(
                                                alpha: 0.8,
                                              ),
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        if (onEdit != null)
                          AppFilteredOpacity(
                            opacity: actionOpacity,
                            child: _EditRouteButton(onTap: onEdit!),
                          ),
                        if (onEdit != null && publiclyAvailable)
                          const SizedBox(width: 8),
                        if (publiclyAvailable)
                          AppFilteredOpacity(
                            opacity: actionOpacity,
                            child: _FavoriteButton(
                              routeId: route.id,
                              compact: compact,
                              onToggle: onFavoriteToggle,
                            ),
                          ),
                      ],
                    ),
                    SizedBox(
                      height: compact && publiclyAvailable ? 1 : AppSpacing.sm,
                    ),
                    if (height >= 260)
                      AppFilteredOpacity(
                        opacity: actionOpacity,
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final tag in chipTags.take(3))
                              _RouteTag(label: tag, compact: compact),
                          ],
                        ),
                      ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (route.ratingAverage != null ||
                                  badgeLabel != null) ...[
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (route.ratingAverage != null) ...[
                                      _RatingPill(
                                        route: route,
                                        compact: compact,
                                      ),
                                      if (badgeLabel != null)
                                        SizedBox(width: compact ? 8 : 6),
                                    ],
                                    if (badgeLabel != null)
                                      Flexible(
                                        child: compact
                                            ? CatalogBadge.onPhoto(
                                                label: badgeLabel,
                                              )
                                            : CatalogBadge(label: badgeLabel),
                                      ),
                                  ],
                                ),
                                SizedBox(height: compact ? 9 : AppSpacing.xs),
                              ],
                              Text(
                                route.name,
                                maxLines: height >= 260 ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.routeTitle.copyWith(
                                  color: Colors.white,
                                  fontSize: compact ? 20.25 : 24,
                                  fontWeight: compact
                                      ? FontWeight.w400
                                      : FontWeight.w600,
                                  letterSpacing: compact ? 0.85 : 0,
                                ),
                              ),
                              SizedBox(height: compact ? 7 : 6),
                              _RouteMetadata(route: route, compact: compact),
                              if (!compact) ...[
                                const SizedBox(height: AppSpacing.xs),
                                _DifficultyRow(
                                  bolts: bolts,
                                  label: routeDifficultyText(route),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        AppFilteredOpacity(
                          opacity: actionOpacity,
                          child: compact
                              ? const _PhotoCircle(
                                  dimension: 48,
                                  fill: Color(0xBD6D6A65),
                                  child: AppAssetIcon(
                                    AppIconography.arrow,
                                    size: 26,
                                  ),
                                )
                              : AppGlassCircle(
                                  dimension: 56,
                                  blur: 12,
                                  fillColor: Colors.white.withValues(
                                    alpha: 0.3,
                                  ),
                                  borderColor: Colors.white.withValues(
                                    alpha: 0.34,
                                  ),
                                  contentColor: Colors.white,
                                  child: const AppAssetIcon(
                                    AppIconography.arrow,
                                    size: 28,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Подходит на 75%» in the style of the rating pill, with the main reason it
/// is not a full match underneath. Temporary look until the design lands.
class _MatchBadge extends StatelessWidget {
  const _MatchBadge({required this.percent, required this.partial, this.note});

  final int percent;
  final bool partial;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final label = partial
        ? 'Подходит на $percent% · по части данных'
        : 'Подходит на $percent%';
    return Semantics(
      label: note == null ? label : '$label. $note',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.46),
              borderRadius: BorderRadius.circular(AppRadii.capsule),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.routeMetadata.copyWith(
                  fontSize: 14,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          if (note != null) ...[
            const SizedBox(height: 4),
            Text(
              note!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.routeMetadata.copyWith(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.92),
                shadows: const [
                  Shadow(blurRadius: 4, color: Color(0x99000000)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RecommendationReason extends StatelessWidget {
  const _RecommendationReason({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return AppGlassPill(
      blur: 8,
      fillColor: AppColors.accentBlue.withValues(alpha: 0.78),
      borderColor: Colors.white.withValues(alpha: 0.22),
      contentColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.auto_awesome_rounded, size: 15),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.routeMetadata.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoCircle extends StatelessWidget {
  const _PhotoCircle({
    required this.dimension,
    required this.fill,
    required this.child,
  });

  final double dimension;
  final Color fill;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: dimension,
    child: AppGlassSurface(
      borderRadius: AppRadii.circle,
      blur: 12,
      plain: true,
      fillColor: fill,
      borderColor: const Color(0x66ffffff),
      borderWidth: 0.75,
      showInnerHighlight: false,
      boxShadow: const [],
      child: Center(child: child),
    ),
  );
}

class _RouteTag extends StatelessWidget {
  const _RouteTag({required this.label, required this.compact});

  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return AppGlassSurface(
      borderRadius: AppRadii.capsule,
      blur: 8,
      fillColor: compact
          ? const Color(0xBD4F5356)
          : Colors.black.withValues(alpha: 0.38),
      borderColor: Colors.white.withValues(alpha: compact ? 0.40 : 0.14),
      borderWidth: compact ? 0.75 : 1,
      showInnerHighlight: !compact,
      boxShadow: compact ? const [] : AppShadows.glass,
      contentColor: compact ? null : Colors.white,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12.5 : 13,
          vertical: 6,
        ),
        child: Text(
          label,
          style: AppTypography.routeMetadata.copyWith(
            fontSize: compact ? 12 : 14,
            letterSpacing: compact ? 0.38 : 0,
            color: Colors.white,
            fontWeight: compact ? FontWeight.w300 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _RatingPill extends StatelessWidget {
  const _RatingPill({required this.route, required this.compact});

  final RouteSummary route;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: compact
            ? const Color(0xCC242322)
            : Colors.black.withValues(alpha: 0.46),
        border: compact
            ? Border.all(
                color: Colors.white.withValues(alpha: 0.28),
                width: 0.75,
              )
            : null,
        borderRadius: BorderRadius.circular(AppRadii.capsule),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.star_rounded,
              color: AppColors.rating,
              size: compact ? 14 : 17,
            ),
            const SizedBox(width: 4),
            Text(
              formatRatingAverage(route.ratingAverage),
              style: AppTypography.routeMetadata.copyWith(
                fontSize: compact ? 12 : 14,
                color: Colors.white,
                fontWeight: compact ? FontWeight.w500 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteMetadata extends StatelessWidget {
  const _RouteMetadata({required this.route, required this.compact});

  final RouteSummary route;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      final color = Colors.white.withValues(alpha: 0.56);
      final style = AppTypography.routeMetadata.copyWith(
        color: color,
        fontSize: 13.25,
        fontWeight: FontWeight.w300,
        letterSpacing: 0.25,
      );
      return Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AppAssetIcon(AppIconography.chatCardLocality, size: 16, color: color),
          Text(routeLocality(route), style: style),
          Container(width: 1, height: 16, color: color),
          AppAssetIcon(AppIconography.chatCardDistance, size: 16, color: color),
          Text(formatDistanceKm(route.distanceMeters), style: style),
        ],
      );
    }
    final style = AppTypography.routeMetadata.copyWith(
      fontSize: 14,
      color: Colors.white.withValues(alpha: 0.82),
    );

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Text(routeLocality(route), style: style),
        Container(
          width: 1,
          height: 15,
          color: Colors.white.withValues(alpha: 0.42),
        ),
        Icon(
          Icons.near_me_outlined,
          size: 15,
          color: Colors.white.withValues(alpha: 0.8),
        ),
        Text(formatDistanceKm(route.distanceMeters), style: style),
      ],
    );
  }
}

class _DifficultyRow extends StatelessWidget {
  const _DifficultyRow({required this.bolts, required this.label});

  final int bolts;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Сложность: $label, $bolts из 5',
      child: Row(
        children: [
          Text(
            'Сложность:',
            style: AppTypography.routeMetadata.copyWith(
              fontSize: 14,
              color: Colors.white.withValues(alpha: 0.82),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          for (var index = 0; index < 5; index++)
            Icon(
              index < bolts ? Icons.bolt : Icons.bolt_outlined,
              size: 17,
              color: index < bolts
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.6),
            ),
        ],
      ),
    );
  }
}

class _EditRouteButton extends StatelessWidget {
  const _EditRouteButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppGlassIconButton(
      semanticLabel: 'Редактировать маршрут',
      onPressed: onTap,
      icon: Icons.edit_outlined,
      dimension: 44,
      iconSize: 20,
      foregroundColor: Colors.white,
      fillColor: Colors.black.withValues(alpha: 0.42),
      borderColor: Colors.white.withValues(alpha: 0.16),
    );
  }
}

class _FavoriteButton extends ConsumerStatefulWidget {
  const _FavoriteButton({
    required this.routeId,
    required this.compact,
    this.onToggle,
  });

  final bool compact;

  final String routeId;
  final Future<void> Function()? onToggle;

  @override
  ConsumerState<_FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends ConsumerState<_FavoriteButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.emphasized,
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1, end: 1.22), weight: 45),
      TweenSequenceItem(tween: Tween(begin: 1.22, end: 1), weight: 55),
    ]).animate(CurvedAnimation(parent: _controller, curve: AppMotion.standard));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    unawaited(AppHaptics.selectionClick());
    unawaited(_controller.forward(from: 0));
    try {
      final onToggle = widget.onToggle;
      if (onToggle == null) {
        await ref.read(favoritesProvider.notifier).toggleRoute(widget.routeId);
      } else {
        await onToggle();
      }
    } on Object {
      if (!mounted) return;
      showAppNotice(context, 'Не удалось обновить избранное');
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(
      favoritesProvider.select(
        (state) => state.routeIds.contains(widget.routeId),
      ),
    );
    final label = selected ? 'Удалить из избранного' : 'Добавить в избранное';
    final icon = ScaleTransition(
      scale: _scale,
      child: AppFavoriteIcon(
        selected: selected,
        size: widget.compact ? 21 : 22,
      ),
    );
    return Semantics(
      key: ValueKey('favorite-toggle-${widget.routeId}'),
      toggled: selected,
      child: widget.compact
          ? SizedBox.square(
              dimension: 44,
              child: IconButton(
                tooltip: label,
                onPressed: _toggle,
                alignment: Alignment.topRight,
                padding: EdgeInsets.zero,
                icon: _PhotoCircle(
                  dimension: 36,
                  fill: const Color(0xC0646566),
                  child: icon,
                ),
              ),
            )
          : AppGlassIconButton(
              semanticLabel: label,
              onPressed: _toggle,
              iconWidget: icon,
              dimension: 44,
              foregroundColor: Colors.white,
              fillColor: Colors.black.withValues(alpha: 0.42),
              borderColor: Colors.white.withValues(alpha: 0.16),
            ),
    );
  }
}

class BuildRouteBanner extends StatelessWidget {
  const BuildRouteBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return AppPressableScale(
      borderRadius: AppRadii.card,
      onTap: () => context.goNamed(AppRouteNames.routeMatch),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: SizedBox(
          height: 246,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                AppImages.coastPineTwilight,
                fit: BoxFit.cover,
                alignment: const Alignment(0.05, 0),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x1F000000),
                      Color(0x26000000),
                      Color(0xC9000000),
                    ],
                    stops: [0, 0.48, 1],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppGlassPill(
                      blur: 10,
                      fillColor: Colors.black.withValues(alpha: 0.42),
                      borderColor: Colors.white.withValues(alpha: 0.82),
                      contentColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Text(
                        '> 250 маршрутов',
                        style: AppTypography.chip.copyWith(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ПОСТРОЙ\nМАРШРУТ',
                                style: AppTypography.welcomeTitle.copyWith(
                                  color: Colors.white,
                                  fontSize: 26,
                                  height: 1.06,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Подбери маршрут для себя\nпо всем параметрам',
                                style: AppTypography.routeMetadata.copyWith(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  fontSize: 13,
                                  height: 1.42,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        AppGlassCircle(
                          dimension: 52,
                          blur: 12,
                          fillColor: Colors.white.withValues(alpha: 0.34),
                          borderColor: Colors.white.withValues(alpha: 0.24),
                          contentColor: Colors.white,
                          child: const AppAssetIcon(
                            AppIconography.arrow,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
