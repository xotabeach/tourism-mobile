import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tourism_mobile/core/cache/api_cache.dart';
import 'package:tourism_mobile/core/config/app_config.dart';
import 'package:tourism_mobile/core/errors/app_failure.dart';
import 'package:tourism_mobile/core/network/api_client.dart';
import 'package:tourism_mobile/core/theme/app_images.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';
import 'package:tourism_mobile/features/profile/data/achievements_repository.dart';
import 'package:tourism_mobile/features/profile/data/mock_profile.dart';
import 'package:tourism_mobile/features/profile/data/offline_own_routes_cache.dart';
import 'package:tourism_mobile/features/profile/data/public_profile_repository.dart';
import 'package:tourism_mobile/features/profile/domain/profile.dart';
import 'package:tourism_mobile/features/routes/application/routes_providers.dart';
import 'package:tourism_mobile/features/settings/application/notifications_inbox_provider.dart';

final publicProfileRepositoryProvider = Provider<PublicProfileRepository>((
  ref,
) {
  return ApiPublicProfileRepository(ref.watch(dioProvider));
});

final Provider<OfflineOwnRoutesCache> offlineOwnRoutesCacheProvider =
    Provider<OfflineOwnRoutesCache>((ref) {
      final id = ref.watch(sessionProvider.select((session) => session.userId));
      return SharedPreferencesOfflineOwnRoutesCache(accountId: id ?? 'guest');
    });

/// Placeholder rank for the real-mode skeleton below — never fabricated
/// numbers, just "we don't know yet".
const _unknownRank = ProfileRank(
  title: 'Недоступно',
  progressPoints: 0,
  nextRankPoints: 1,
  leaderboardPlace: 0,
);

/// Synchronous "what we know without a network round-trip" snapshot: own
/// display name/avatar/cover from the session, nothing else. [publicProfileProvider]
/// overlays the real rank/achievements/stats on top of this once it loads —
/// this value should only ever reach the screen as a brief pre-load skeleton
/// or an error fallback, so it must never carry fabricated progress numbers
/// (bug found 2026-09-06: an API error other than [NetworkFailure] used to
/// fall back to this provider, which returned [MockProfile]'s fake rank and
/// achievements as if they were real).
///
/// `DATA_SOURCE=mock` builds are the one deliberate exception — there is no
/// backend to overlay real data on top, so this *is* the full preview
/// experience, and it stays [MockProfile] in full.
final profileProvider = Provider<ProfileSnapshot>((ref) {
  // Only what the snapshot shows: watching the whole session rebuilt the
  // profile on every token refresh and «offline» flip.
  final session = ref.watch(
    sessionProvider.select(
      (s) => (
        displayName: s.displayName,
        avatarUrl: s.avatarUrl,
        coverUrl: s.coverUrl,
      ),
    ),
  );
  final config = ref.watch(appConfigProvider);
  String? resolvedOrLocal(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    if (raw.startsWith('file://')) {
      return raw;
    }
    return AppImages.resolveMediaUrl(config, raw);
  }

  if (config.useMockData) {
    return MockProfile.snapshot(
      displayName: session.displayName,
      avatarImageUrl: resolvedOrLocal(session.avatarUrl),
      coverImageUrl: resolvedOrLocal(session.coverUrl),
    );
  }

  return ProfileSnapshot(
    displayName: (session.displayName?.trim().isNotEmpty ?? false)
        ? session.displayName!.trim()
        : '',
    rank: _unknownRank,
    coverImageAsset: AppImages.defaultProfileCover,
    avatarImageUrl: resolvedOrLocal(session.avatarUrl),
    coverImageUrl: resolvedOrLocal(session.coverUrl),
    achievementPages: const [],
    publishedRoutes: const [],
  );
});

final profileSubscriptionsProvider = FutureProvider<List<PublicUserProfile>>((
  ref,
) async {
  final config = ref.watch(appConfigProvider);
  if (config.useMockData) {
    return const [
      PublicUserProfile(
        id: 'mock-user',
        displayName: 'Никита Можаров',
        coverUrl: AppImages.defaultProfileCover,
        travelPoints: 12500,
        rankSlug: 'advanced_hiker',
        rankTitle: 'Продвинутый пешеход',
        nextRankPoints: 25000,
        leaderboardPlace: 1,
      ),
      PublicUserProfile(
        id: 'mock-maria',
        displayName: 'Мария Крымская',
        travelPoints: 8480,
        rankSlug: 'explorer',
        rankTitle: 'Исследователь',
        nextRankPoints: 15000,
        leaderboardPlace: 2,
        isExpert: true,
        expertTitle: 'Эксперт КрымТрип',
      ),
      PublicUserProfile(
        id: 'mock-artem',
        displayName: 'Артём Ветров',
        travelPoints: 740,
        rankSlug: 'novice',
        rankTitle: 'Новичок',
        nextRankPoints: 1000,
        leaderboardPlace: 3,
      ),
    ];
  }
  final viewer = ref.watch(
    sessionProvider.select((s) => (s.userId, s.isAuthenticated)),
  );
  if (!viewer.$2) return const [];
  var active = true;
  ref.onDispose(() => active = false);
  final result = await ref
      .watch(publicProfileRepositoryProvider)
      .subscriptions();
  if (active) expirePersonalSnapshot(ref);
  return result;
});

// Experts are excluded from the real leaderboard query (they'd dominate
// every slot on points alone) — mock mode mirrors that so it does not show
// behaviour the API never actually has.
const _mockLeaderboard = [
  PublicUserProfile(
    id: 'mock-user',
    displayName: 'Никита Можаров',
    coverUrl: AppImages.defaultProfileCover,
    travelPoints: 12500,
    rankSlug: 'advanced_hiker',
    rankTitle: 'Продвинутый пешеход',
    nextRankPoints: 25000,
    leaderboardPlace: 1,
  ),
  PublicUserProfile(
    id: 'mock-maria',
    displayName: 'Мария Крымская',
    travelPoints: 8480,
    rankSlug: 'explorer',
    rankTitle: 'Исследователь',
    nextRankPoints: 10000,
    leaderboardPlace: 2,
  ),
  PublicUserProfile(
    id: 'mock-artem',
    displayName: 'Артём Ветров',
    travelPoints: 740,
    leaderboardPlace: 3,
  ),
];

final topTravelersProvider = FutureProvider<List<PublicUserProfile>>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.useMockData) return Future.value(_mockLeaderboard);
  return ref.watch(publicProfileRepositoryProvider).leaderboard(limit: 3);
});

final travelersLeaderboardProvider = FutureProvider<List<PublicUserProfile>>((
  ref,
) {
  final config = ref.watch(appConfigProvider);
  if (config.useMockData) return Future.value(_mockLeaderboard);
  return ref.watch(publicProfileRepositoryProvider).leaderboard(limit: 100);
});

final currentLeaderboardTravelerProvider = FutureProvider<PublicUserProfile?>((
  ref,
) async {
  final session = ref.watch(sessionProvider.select((s) => (userId: s.userId)));
  final config = ref.watch(appConfigProvider);
  if (config.useMockData) {
    return _mockLeaderboard.first;
  }
  final userId = session.userId;
  if (userId == null || userId.isEmpty) return null;
  return ref.watch(publicProfileRepositoryProvider).getUser(userId);
});

final userAchievementsProvider =
    FutureProvider.family<List<ProfileAchievement>, String>((
      ref,
      userId,
    ) async {
      final config = ref.watch(appConfigProvider);
      if (config.useMockData) {
        return [for (final page in MockProfile.achievementPages) ...page];
      }
      final ownId = ref.watch(sessionProvider.select((s) => s.userId));
      var active = true;
      ref.onDispose(() => active = false);
      final result = await (ownId == userId
          ? ref.watch(achievementsRepositoryProvider).list()
          : ref.watch(publicProfileRepositoryProvider).achievements(userId));
      if (active) expirePersonalSnapshot(ref);
      return result;
    });

ProfileRank _rankFromUser(PublicUserProfile user) {
  return ProfileRank(
    title: user.rankTitle,
    progressPoints: user.travelPoints,
    nextRankPoints: user.nextRankPoints,
    leaderboardPlace: user.leaderboardPlace,
  );
}

/// Public/view profile by user id. Always loads API routes; for the signed-in
/// user keeps local session avatar/cover and mock gamification chrome.
final publicProfileProvider = FutureProvider.family<ProfileSnapshot, String>((
  ref,
  userId,
) async {
  // Only who is looking. The whole session changes on every token refresh
  // and «offline» flip; watching it restarted a load that was half done, and
  // the profile stayed on its skeleton while that kept happening (BACKEND-6).
  final session = ref.watch(sessionProvider.select((s) => (userId: s.userId)));
  final config = ref.watch(appConfigProvider);
  final isOwn = session.userId != null && session.userId == userId;

  if (config.useMockData) {
    final own = ref.watch(profileProvider);
    if (isOwn) {
      return own;
    }
    final routes = await ref.watch(routesRepositoryProvider).listRoutes();
    return ProfileSnapshot(
      displayName: userId == 'mock-maria' ? 'Мария Крымская' : 'Путешественник',
      rank: MockProfile.rank,
      coverImageAsset: AppImages.defaultProfileCover,
      achievementPages: MockProfile.achievementPages,
      publishedRoutes: routes.items
          .where((route) => route.ownerUserId == userId)
          .toList(),
      isExpert: userId == 'mock-maria',
      expertTitle: userId == 'mock-maria' ? 'Эксперт КрымТрип' : null,
      completedRoutesCount: 5,
      publishedRoutesCount: 3,
      reviewsWrittenCount: 2,
      totalDistanceMeters: 68000,
      publishedArticlesCount: 2,
      articleLikesCount: 41,
    );
  }

  final own = isOwn ? ref.watch(profileProvider) : null;
  final offlineCache = isOwn ? ref.watch(offlineOwnRoutesCacheProvider) : null;
  final profiles = ref.watch(publicProfileRepositoryProvider);
  final routesRepo = isOwn ? ref.watch(routesRepositoryProvider) : null;
  var active = true;
  ref.onDispose(() => active = false);
  final achievementsProvider = userAchievementsProvider(userId);
  try {
    final bundle = await profiles.fetch(userId);
    if (!active) throw const NotFoundFailure();
    final achievements = await ref.watch(achievementsProvider.future);
    String? resolve(String? raw) => AppImages.resolveMediaUrl(config, raw);
    final rank = _rankFromUser(bundle.user);
    final achievementPages = pageUnlockedAchievements(achievements);

    if (isOwn) {
      final ownSnapshot = own!;
      if (!active) throw const NotFoundFailure();
      final ownRoutes = await routesRepo!.listMyRoutes();
      if (!active) throw const NotFoundFailure();
      unawaited(offlineCache!.save(userId, ownRoutes.items));
      expirePersonalSnapshot(ref);
      // Своё фото берём с сервера, а не из сессии. Сессия знает только то,
      // что загрузили на этом устройстве: после переустановки или входа с
      // другого телефона там пусто, и профиль показывал моковую заглушку
      // вместо настоящего аватара (баг 2026-09-04).
      //
      // Локальный file:// — исключение: это снимок, который прямо сейчас
      // выбрали и ещё не догрузили, и он должен быть виден сразу.
      String? ownImage(String? local, String? remote) {
        if (local != null && local.startsWith('file://')) {
          return local;
        }
        return resolve(remote) ?? local;
      }

      return ProfileSnapshot(
        displayName: ownSnapshot.displayName,
        rank: rank,
        coverImageAsset: ownSnapshot.coverImageAsset,
        avatarImageUrl: ownImage(
          ownSnapshot.avatarImageUrl,
          bundle.user.avatarUrl,
        ),
        // A server-side cover reset must also clear an old URL cached in the
        // session. Only an upload preview not sent yet may override the API.
        coverImageUrl: ownSnapshot.coverImageUrl?.startsWith('file://') == true
            ? ownSnapshot.coverImageUrl
            : resolve(bundle.user.coverUrl),
        achievementPages: achievementPages,
        publishedRoutes: ownRoutes.items,
        likedByMe: false,
        isExpert: bundle.user.isExpert,
        expertTitle: bundle.user.expertTitle,
        travelPoints: bundle.user.travelPoints,
        followersCount: bundle.user.followersCount,
        followingCount: bundle.user.followingCount,
        completedRoutesCount: bundle.user.completedRoutesCount,
        publishedRoutesCount: bundle.user.publishedRoutesCount,
        reviewsWrittenCount: bundle.user.reviewsWrittenCount,
        totalDistanceMeters: bundle.user.totalDistanceMeters,
        publishedArticlesCount: bundle.user.publishedArticlesCount,
        articleLikesCount: bundle.user.articleLikesCount,
      );
    }

    if (!active) throw const NotFoundFailure();
    expirePersonalSnapshot(ref);
    return ProfileSnapshot(
      displayName: bundle.user.displayName,
      rank: rank,
      coverImageAsset: AppImages.defaultProfileCover,
      avatarImageUrl: resolve(bundle.user.avatarUrl),
      coverImageUrl: resolve(bundle.user.coverUrl),
      beanKind: bundle.user.beanKind,
      beanHat: bundle.user.beanHat,
      achievementPages: achievementPages,
      publishedRoutes: bundle.routes,
      likedByMe: bundle.user.likedByMe,
      blockedByMe: bundle.user.blockedByMe,
      isExpert: bundle.user.isExpert,
      expertTitle: bundle.user.expertTitle,
      travelPoints: bundle.user.travelPoints,
      followersCount: bundle.user.followersCount,
      followingCount: bundle.user.followingCount,
      completedRoutesCount: bundle.user.completedRoutesCount,
      publishedRoutesCount: bundle.user.publishedRoutesCount,
      reviewsWrittenCount: bundle.user.reviewsWrittenCount,
      totalDistanceMeters: bundle.user.totalDistanceMeters,
      publishedArticlesCount: bundle.user.publishedArticlesCount,
      articleLikesCount: bundle.user.articleLikesCount,
    );
  } on NetworkFailure {
    // A visitor's profile has no reasonable offline story — only the owner
    // gets a degraded fallback, built entirely from local data (session
    // cache + the last successful own-routes fetch), never fabricated
    // numbers.
    if (own == null) {
      rethrow;
    }
    if (!active) throw const NotFoundFailure();
    final cachedRoutes = await offlineCache!.read(userId) ?? const [];
    if (!active) throw const NotFoundFailure();
    return ProfileSnapshot(
      displayName: own.displayName,
      rank: const ProfileRank(
        title: 'Недоступно офлайн',
        progressPoints: 0,
        nextRankPoints: 1,
        leaderboardPlace: 0,
      ),
      coverImageAsset: own.coverImageAsset,
      avatarImageUrl: own.avatarImageUrl,
      coverImageUrl: own.coverImageUrl,
      achievementPages: const [],
      publishedRoutes: cachedRoutes,
    );
  }
});

final profileLikeControllerProvider =
    AsyncNotifierProvider<ProfileLikeController, void>(
      ProfileLikeController.new,
    );

class ProfileLikeController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<void> toggle(String userId) async {
    final current = ref.read(publicProfileProvider(userId)).valueOrNull;
    final liked = current?.likedByMe ?? false;
    final repo = ref.read(publicProfileRepositoryProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      if (liked) {
        await repo.unlike(userId);
      } else {
        await repo.like(userId);
        unawaited(ref.read(notificationsInboxProvider.notifier).softRefresh());
      }
      ref.invalidate(publicProfileProvider(userId));
      final selfId = ref.read(sessionProvider).userId;
      if (selfId != null && selfId.isNotEmpty && selfId != userId) {
        ref.invalidate(publicProfileProvider(selfId));
      }
      ref.invalidate(profileSubscriptionsProvider);
    });
  }
}
