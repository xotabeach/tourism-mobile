import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPage;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tourism_mobile/core/design/app_motion.dart';
import 'package:tourism_mobile/core/diagnostics/route_open_watch.dart';
import 'package:tourism_mobile/features/articles/presentation/article_details_screen.dart';
import 'package:tourism_mobile/features/articles/presentation/article_editor_screen.dart';
import 'package:tourism_mobile/features/auth/presentation/auth_identity_screen.dart';
import 'package:tourism_mobile/features/auth/presentation/auth_otp_screen.dart';
import 'package:tourism_mobile/features/companions/presentation/character_screen.dart';
import 'package:tourism_mobile/features/companions/presentation/companion_group_screen.dart';
import 'package:tourism_mobile/features/companions/presentation/invite_privacy_screen.dart';
import 'package:tourism_mobile/features/home/presentation/all_list_screen.dart';
import 'package:tourism_mobile/features/home/presentation/home_screen.dart';
import 'package:tourism_mobile/features/my_routes/presentation/my_routes_screen.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';
import 'package:tourism_mobile/features/onboarding/presentation/welcome_screen.dart';
import 'package:tourism_mobile/features/places/presentation/place_details_screen.dart';
import 'package:tourism_mobile/features/places/presentation/places_catalog_screen.dart';
import 'package:tourism_mobile/features/profile/presentation/achievements_screen.dart';
import 'package:tourism_mobile/features/profile/presentation/profile_screen.dart';
import 'package:tourism_mobile/features/profile/presentation/travelers_leaderboard_screen.dart';
import 'package:tourism_mobile/features/route_execution/presentation/route_execution_screen.dart';
import 'package:tourism_mobile/features/route_execution/presentation/start_route_sheet.dart';
import 'package:tourism_mobile/features/route_match/domain/route_match_models.dart';
import 'package:tourism_mobile/features/route_match/presentation/chat_history_screen.dart';
import 'package:tourism_mobile/features/route_match/presentation/route_match_results_screen.dart';
import 'package:tourism_mobile/features/route_match/presentation/route_match_screen.dart';
import 'package:tourism_mobile/features/route_publish/presentation/route_publish_screen.dart';
import 'package:tourism_mobile/features/routes/domain/route.dart';
import 'package:tourism_mobile/features/routes/presentation/route_details_screen.dart';
import 'package:tourism_mobile/features/routes/presentation/routes_catalog_screen.dart';
import 'package:tourism_mobile/features/routes/presentation/standalone_route_details_screen.dart';
import 'package:tourism_mobile/features/search/presentation/search_screen.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_account_screens.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_app_icon_screen.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_changelog_screen.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_legal_screens.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_notifications_inbox_screen.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_preferences_quiz_screen.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_prefs_screens.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_screen.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_support_screens.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_travel_plus_checkout_screen.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_travel_plus_screen.dart';
import 'package:tourism_mobile/routing/shell/app_shell_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Opens a route's page from anywhere (FRONTEND-85, spec 47 D11).
///
/// `/routes/:id` lives in the «Маршруты» tab. From a screen inside the tabs
/// that is the page to open; from a screen on the root navigator (search,
/// a place opened from an article, a notification) a push into it leaves an
/// empty page, so those open the root-level `/route/:id` instead. Either way
/// [RouteOpenWatch] waits for the page to appear.
void openRouteDetails(
  BuildContext context,
  String routeId, {
  RouteSummary? summary,
  bool reviews = false,
  String? reviewId,
}) {
  final router = GoRouter.of(context);
  final outside = Navigator.of(context) == _rootNavigatorKey.currentState;
  _openRoute(
    router,
    routeId,
    standalone: outside,
    summary: summary,
    reviews: reviews,
    reviewId: reviewId,
    from: GoRouterState.of(context).matchedLocation,
  );
}

/// [openRouteDetails] without a screen to start from: a push notification
/// or the notification inbox. Always the root-level page.
void openRouteDetailsFromRouter(
  GoRouter router,
  String routeId, {
  bool reviews = false,
  String? reviewId,
  String from = 'notification',
}) => _openRoute(
  router,
  routeId,
  standalone: true,
  reviews: reviews,
  reviewId: reviewId,
  from: from,
);

void _openRoute(
  GoRouter router,
  String routeId, {
  required bool standalone,
  required String from,
  RouteSummary? summary,
  bool reviews = false,
  String? reviewId,
}) {
  RouteOpenWatch.expect(routeId, from: from);
  unawaited(
    router.pushNamed(
      standalone
          ? AppRouteNames.routeDetailsStandalone
          : AppRouteNames.routeDetails,
      pathParameters: {'id': routeId},
      queryParameters: {
        if (reviews || reviewId != null) 'tab': 'reviews',
        'review': ?reviewId,
      },
      extra: summary,
    ),
  );
}

abstract final class AppRouteNames {
  static const welcome = 'welcome';
  static const authIdentity = 'auth-identity';
  static const authOtp = 'auth-otp';
  static const privacyPolicy = 'privacy-policy';
  static const personalDataConsent = 'personal-data-consent';
  static const home = 'home';
  static const places = 'places';
  static const placeDetails = 'place-details';
  static const routePlaceDetails = 'route-place-details';
  static const routes = 'routes';
  static const routeDetails = 'route-details';
  static const routeExecution = 'route-execution';
  static const favorites = 'favorites'; // legacy alias → routeMatch
  static const routeMatch = 'route-match';
  static const routeMatchResults = 'route-match-results';
  static const routeMatchResume = 'route-match-resume';
  static const articleDetails = 'article-details';
  static const routeDetailsStandalone = 'route-details-standalone';
  static const userProfileStandalone = 'user-profile-standalone';
  static const placeDetailsStandalone = 'place-details-standalone';
  static const companionGroup = 'companion-group';
  static const settingsCharacter = 'settings-character';
  static const articleEditor = 'article-editor';
  static const chatHistory = 'chat-history';
  static const routePublish = 'route-publish';
  static const myRoutes = 'my-routes';
  static const profile = 'profile';
  static const achievements = 'achievements';
  static const userProfile = 'user-profile';
  static const travelersLeaderboard = 'travelers-leaderboard';
  static const homeAllList = 'home-all-list';
  static const settings = 'settings';
  static const settingsAccount = 'settings-account';
  static const settingsChangeName = 'settings-change-name';
  static const settingsChangePhoto = 'settings-change-photo';
  static const settingsAppIcon = 'settings-app-icon';
  static const settingsChangePhone = 'settings-change-phone';
  static const settingsInvites = 'settings-invites';
  static const settingsChangePreferences = 'settings-change-preferences';
  static const settingsNotifications = 'settings-notifications';
  static const settingsNotificationsInbox = 'settings-notifications-inbox';
  static const settingsOffline = 'settings-offline';
  static const settingsAbout = 'settings-about';
  static const settingsChangelog = 'settings-changelog';
  static const settingsAppearance = 'settings-appearance';
  static const settingsLegalDocument = 'settings-legal-document';
  static const settingsCompanyDetails = 'settings-company-details';
  static const settingsContacts = 'settings-contacts';
  static const settingsSupport = 'settings-support';
  static const settingsFaqCategory = 'settings-faq-category';
  static const settingsFaqAnswer = 'settings-faq-answer';
  static const settingsChat = 'settings-chat';
  static const settingsReport = 'settings-report';
  static const settingsReportApp = 'settings-report-app';
  static const settingsReportRoute = 'settings-report-route';
  static const settingsThanks = 'settings-thanks';
  static const settingsTravelPlus = 'settings-travel-plus';
  static const settingsTravelPlusCheckout = 'settings-travel-plus-checkout';
  static const search = 'search';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _SessionListenable(ref);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: WelcomeScreen.routePath,
    refreshListenable: refresh,
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      // A provisional session (shown from the cached identity while the
      // start-up refresh runs) already knows where the person belongs.
      if (!session.isHydrated && !session.isProvisional) {
        return null;
      }
      final completed = session.onboardingCompleted;
      final loc = state.matchedLocation;
      final onOnboarding =
          loc == WelcomeScreen.routePath ||
          loc == AuthIdentityScreen.routePath ||
          loc == AuthOtpScreen.routePath;
      final onPublicLegal =
          loc == '/privacy-policy' || loc == '/personal-data-consent';

      if (!completed && !onOnboarding && !onPublicLegal) {
        return WelcomeScreen.routePath;
      }
      if (completed && onOnboarding) {
        return HomeScreen.routePath;
      }
      if (!completed &&
          loc == AuthOtpScreen.routePath &&
          (session.phone == null || session.phone!.isEmpty)) {
        return AuthIdentityScreen.routePath;
      }
      return null;
    },
    routes: [
      GoRoute(
        name: AppRouteNames.welcome,
        path: WelcomeScreen.routePath,
        pageBuilder: (context, state) =>
            _appTransitionPage(state, const WelcomeScreen()),
      ),
      GoRoute(
        name: AppRouteNames.authIdentity,
        path: AuthIdentityScreen.routePath,
        pageBuilder: (context, state) =>
            _appTransitionPage(state, const AuthIdentityScreen()),
      ),
      GoRoute(
        name: AppRouteNames.authOtp,
        path: AuthOtpScreen.routePath,
        // CupertinoPage enables iOS edge-swipe back to phone entry.
        pageBuilder: (context, state) => CupertinoPage<void>(
          key: state.pageKey,
          child: const AuthOtpScreen(),
        ),
      ),
      GoRoute(
        name: AppRouteNames.privacyPolicy,
        path: '/privacy-policy',
        pageBuilder: (context, state) => _appTransitionPage(
          state,
          const Material(
            child: SettingsLegalDocumentScreen(
              documentId: 'privacy',
              fallbackRoute: WelcomeScreen.routePath,
            ),
          ),
        ),
      ),
      GoRoute(
        name: AppRouteNames.personalDataConsent,
        path: '/personal-data-consent',
        pageBuilder: (context, state) => _appTransitionPage(
          state,
          const Material(
            child: SettingsLegalDocumentScreen(
              documentId: 'personal-data',
              fallbackRoute: WelcomeScreen.routePath,
            ),
          ),
        ),
      ),
      GoRoute(
        name: AppRouteNames.search,
        path: SearchScreen.routePath,
        pageBuilder: (context, state) =>
            _appTransitionPage(state, const SearchScreen()),
      ),
      GoRoute(
        name: AppRouteNames.routeMatchResume,
        path: '${RouteMatchScreen.routePath}/resume',
        pageBuilder: (context, state) {
          return CupertinoPage<void>(
            key: state.pageKey,
            child: RouteMatchScreen(
              resumeSession: state.extra is RoutePlanningSession
                  ? state.extra! as RoutePlanningSession
                  : null,
            ),
          );
        },
      ),
      GoRoute(
        // Declared before `/articles/:id` so the literal segment wins the
        // match instead of being read as an article id.
        name: AppRouteNames.articleEditor,
        path: ArticleEditorScreen.routePath,
        pageBuilder: (context, state) {
          final articleId = state.uri.queryParameters['articleId'];
          return CupertinoPage<void>(
            key: state.pageKey,
            child: ArticleEditorScreen(articleId: articleId),
          );
        },
      ),
      GoRoute(
        // Детали маршрута, открытые не из вкладки «Маршруты», а с экрана вне
        // шелла (статья). Отдельный путь, потому что `/routes/:id` живёт в
        // ветке таба: push из корневого навигатора в маршрут ветки роняет
        // Navigator на дублирующихся ключах страниц и оставляет пустой экран.
        // Через этот путь возврат ведёт обратно в статью, а не на вкладку.
        name: AppRouteNames.routeDetailsStandalone,
        path: '/route/:id',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final id = state.pathParameters['id']!;
          return CupertinoPage<void>(
            key: state.pageKey,
            child: StandaloneRouteDetailsScreen(
              routeId: id,
              initialRoute: state.extra is RouteSummary
                  ? state.extra! as RouteSummary
                  : null,
              openReviews: state.uri.queryParameters['tab'] == 'reviews',
              focusReviewId: state.uri.queryParameters['review'],
            ),
          );
        },
      ),
      GoRoute(
        // A group of companions (spec 11b): from the route page, an
        // invitation or a notification.
        name: AppRouteNames.companionGroup,
        path: '/companions/:groupId',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => CupertinoPage<void>(
          key: state.pageKey,
          child: CompanionGroupScreen(
            groupId: state.pathParameters['groupId']!,
          ),
        ),
      ),
      GoRoute(
        // Место, открытое из статьи, — по той же причине, что и маршрут
        // выше: `/home/places/:id` живёт в ветке таба «Главная».
        name: AppRouteNames.placeDetailsStandalone,
        path: '/place/:id',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final id = state.pathParameters['id']!;
          return CupertinoPage<void>(
            key: state.pageKey,
            child: PlaceDetailsScreen(placeId: id),
          );
        },
      ),
      GoRoute(
        // Профиль автора, открытый из статьи. По той же причине, что и
        // маршрут выше: `/profile/users/:userId` — маршрут ветки таба, и push
        // в него с экрана вне шелла даёт пустой экран. Шелл гостевому профилю
        // никаких действий не добавляет (только режим кнопки «назад» у панели),
        // поэтому здесь ничего не теряется, а возврат ведёт обратно в статью.
        name: AppRouteNames.userProfileStandalone,
        path: '/user/:userId',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final userId = state.pathParameters['userId']!;
          return CupertinoPage<void>(
            key: state.pageKey,
            // Outside the tabs there is no shell Scaffold above the profile;
            // without a Material its texts fell back to the yellow-underlined
            // debug style (FRONTEND-99). The profile paints its own ground.
            child: Material(
              type: MaterialType.transparency,
              child: ProfileScreen(userId: userId),
            ),
          );
        },
      ),
      GoRoute(
        // Reachable from route details, place details, and any profile —
        // not scoped to a single tab shell branch.
        name: AppRouteNames.articleDetails,
        path: ArticleDetailsScreen.routePath,
        pageBuilder: (context, state) {
          final id = state.pathParameters['id']!;
          return CupertinoPage<void>(
            key: state.pageKey,
            child: ArticleDetailsScreen(
              articleId: id,
              focusCommentId: state.uri.queryParameters['comment'],
            ),
          );
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShellScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: AppRouteNames.home,
                path: HomeScreen.routePath,
                builder: (context, state) => const HomeScreen(),
                routes: [
                  // Places stay in-app but outside the tab bar.
                  GoRoute(
                    name: AppRouteNames.places,
                    path: 'places',
                    builder: (context, state) => const PlacesCatalogScreen(),
                    routes: [
                      GoRoute(
                        name: AppRouteNames.placeDetails,
                        path: ':id',
                        pageBuilder: (context, state) {
                          final id = state.pathParameters['id']!;
                          return CupertinoPage<void>(
                            key: state.pageKey,
                            child: PlaceDetailsScreen(placeId: id),
                          );
                        },
                      ),
                    ],
                  ),
                  GoRoute(
                    name: AppRouteNames.travelersLeaderboard,
                    path: TravelersLeaderboardScreen.routePath,
                    pageBuilder: (context, state) {
                      return CupertinoPage<void>(
                        key: state.pageKey,
                        child: const TravelersLeaderboardScreen(),
                      );
                    },
                  ),
                  GoRoute(
                    name: AppRouteNames.homeAllList,
                    path: AllListScreen.routePath,
                    pageBuilder: (context, state) {
                      final mode = state.extra is HomeListMode
                          ? state.extra! as HomeListMode
                          : HomeListMode.routes;
                      return CupertinoPage<void>(
                        key: state.pageKey,
                        child: AllListScreen(initialMode: mode),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: AppRouteNames.routes,
                path: RoutesCatalogScreen.routePath,
                builder: (context, state) => const RoutesCatalogScreen(),
                routes: [
                  GoRoute(
                    name: AppRouteNames.routeDetails,
                    path: ':id',
                    pageBuilder: (context, state) {
                      final id = state.pathParameters['id']!;
                      final initialRoute = state.extra is RouteSummary
                          ? state.extra! as RouteSummary
                          : null;
                      return CupertinoPage<void>(
                        key: state.pageKey,
                        child: RouteDetailsScreen(
                          routeId: id,
                          initialRoute: initialRoute,
                          openReviews:
                              state.uri.queryParameters['tab'] == 'reviews',
                          focusReviewId: state.uri.queryParameters['review'],
                        ),
                      );
                    },
                    routes: [
                      GoRoute(
                        name: AppRouteNames.routeExecution,
                        path: 'execution',
                        // Корневой навигатор: экран прохождения и так прячет
                        // плавающую панель (см. hideFloatingNav в шелле), а на
                        // корне он ещё и открывается из любого контекста —
                        // в том числе со standalone-карточки маршрута ниже.
                        parentNavigatorKey: _rootNavigatorKey,
                        pageBuilder: (context, state) {
                          final routeId = state.pathParameters['id']!;
                          return CupertinoPage<void>(
                            key: state.pageKey,
                            child: RouteExecutionScreen(
                              routeId: routeId,
                              startApproval: state.extra is RouteStartApproval
                                  ? state.extra! as RouteStartApproval
                                  : null,
                              openOnly:
                                  state.uri.queryParameters['open'] == '1',
                              companionGroupId:
                                  state.uri.queryParameters['group'],
                            ),
                          );
                        },
                      ),
                      GoRoute(
                        name: AppRouteNames.routePlaceDetails,
                        path: 'place/:placeId',
                        pageBuilder: (context, state) {
                          final placeId = state.pathParameters['placeId']!;
                          return CupertinoPage<void>(
                            key: state.pageKey,
                            child: PlaceDetailsScreen(placeId: placeId),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: AppRouteNames.routeMatch,
                path: RouteMatchScreen.routePath,
                builder: (context, state) => const RouteMatchScreen(),
                routes: [
                  GoRoute(
                    name: AppRouteNames.routeMatchResults,
                    path: RouteMatchResultsScreen.routePath,
                    pageBuilder: (context, state) {
                      return CupertinoPage<void>(
                        key: state.pageKey,
                        child: const RouteMatchResultsScreen(),
                      );
                    },
                  ),
                ],
              ),
              GoRoute(
                name: AppRouteNames.routePublish,
                path: RoutePublishScreen.routePath,
                pageBuilder: (context, state) =>
                    _appTransitionPage(state, const RoutePublishScreen()),
              ),
              // Legacy deep link used by older builds / tests.
              GoRoute(
                name: AppRouteNames.favorites,
                path: '/favorites',
                redirect: (context, state) => RouteMatchScreen.routePath,
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: AppRouteNames.myRoutes,
                path: MyRoutesScreen.routePath,
                builder: (context, state) => const MyRoutesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: AppRouteNames.profile,
                path: ProfileScreen.routePath,
                builder: (context, state) => const ProfileScreen(),
                routes: [
                  GoRoute(
                    name: AppRouteNames.userProfile,
                    path: ProfileScreen.userRoutePath,
                    pageBuilder: (context, state) {
                      final userId = state.pathParameters['userId']!;
                      return CupertinoPage<void>(
                        key: state.pageKey,
                        child: ProfileScreen(userId: userId),
                      );
                    },
                  ),
                  GoRoute(
                    name: AppRouteNames.achievements,
                    path: AchievementsScreen.routePath,
                    pageBuilder: (context, state) => CupertinoPage<void>(
                      key: state.pageKey,
                      child: AchievementsScreen(
                        initialAchievementId:
                            state.uri.queryParameters["achievementId"],
                      ),
                    ),
                  ),
                  GoRoute(
                    name: AppRouteNames.settings,
                    path: SettingsScreen.routePath,
                    pageBuilder: (context, state) => CupertinoPage<void>(
                      key: state.pageKey,
                      child: const SettingsScreen(),
                    ),
                    routes: [
                      GoRoute(
                        name: AppRouteNames.chatHistory,
                        path: ChatHistoryScreen.routePath,
                        pageBuilder: (context, state) => CupertinoPage<void>(
                          key: state.pageKey,
                          child: const ChatHistoryScreen(),
                        ),
                      ),
                      GoRoute(
                        name: AppRouteNames.settingsAccount,
                        path: 'account',
                        pageBuilder: (context, state) => CupertinoPage<void>(
                          key: state.pageKey,
                          child: const SettingsAccountScreen(),
                        ),
                        routes: [
                          GoRoute(
                            name: AppRouteNames.settingsChangeName,
                            path: 'name',
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const SettingsChangeNameScreen(),
                                ),
                          ),
                          GoRoute(
                            name: AppRouteNames.settingsChangePhoto,
                            path: 'photo',
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const SettingsChangePhotoScreen(),
                                ),
                          ),
                          GoRoute(
                            name: AppRouteNames.settingsCharacter,
                            path: CharacterScreen.routePath,
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const CharacterScreen(),
                                ),
                          ),
                          GoRoute(
                            name: AppRouteNames.settingsAppIcon,
                            path: SettingsAppIconScreen.routePath,
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const SettingsAppIconScreen(),
                                ),
                          ),
                          GoRoute(
                            // Who may invite me, and whom I blocked
                            // (FRONTEND-63).
                            name: AppRouteNames.settingsInvites,
                            path: InvitePrivacyScreen.routePath,
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const InvitePrivacyScreen(),
                                ),
                          ),
                          GoRoute(
                            name: AppRouteNames.settingsChangePhone,
                            path: 'phone',
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const SettingsChangePhoneScreen(),
                                ),
                          ),
                          GoRoute(
                            name: AppRouteNames.settingsChangePreferences,
                            path: 'preferences',
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const SettingsPreferencesQuizScreen(),
                                ),
                          ),
                        ],
                      ),
                      GoRoute(
                        name: AppRouteNames.settingsNotifications,
                        path: 'notifications',
                        pageBuilder: (context, state) => CupertinoPage<void>(
                          key: state.pageKey,
                          child: const SettingsNotificationsScreen(),
                        ),
                        routes: [
                          GoRoute(
                            name: AppRouteNames.settingsNotificationsInbox,
                            path: 'inbox',
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child:
                                      const SettingsNotificationsInboxScreen(),
                                ),
                          ),
                        ],
                      ),
                      GoRoute(
                        name: AppRouteNames.settingsOffline,
                        path: 'offline',
                        pageBuilder: (context, state) => CupertinoPage<void>(
                          key: state.pageKey,
                          child: const SettingsOfflineScreen(),
                        ),
                      ),
                      GoRoute(
                        name: AppRouteNames.settingsAppearance,
                        path: SettingsAppearanceScreen.routePath,
                        pageBuilder: (context, state) => CupertinoPage<void>(
                          key: state.pageKey,
                          child: const SettingsAppearanceScreen(),
                        ),
                      ),
                      GoRoute(
                        name: AppRouteNames.settingsAbout,
                        path: 'about',
                        pageBuilder: (context, state) => CupertinoPage<void>(
                          key: state.pageKey,
                          child: const SettingsAboutScreen(),
                        ),
                        routes: [
                          GoRoute(
                            name: AppRouteNames.settingsChangelog,
                            path: SettingsChangelogScreen.routePath,
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const SettingsChangelogScreen(),
                                ),
                          ),
                          GoRoute(
                            name: AppRouteNames.settingsLegalDocument,
                            path: SettingsLegalDocumentScreen.routePath,
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: SettingsLegalDocumentScreen(
                                    documentId: state.pathParameters['id']!,
                                  ),
                                ),
                          ),
                          GoRoute(
                            name: AppRouteNames.settingsCompanyDetails,
                            path: SettingsCompanyDetailsScreen.routePath,
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const SettingsCompanyDetailsScreen(),
                                ),
                          ),
                          GoRoute(
                            name: AppRouteNames.settingsContacts,
                            path: SettingsContactsScreen.routePath,
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const SettingsContactsScreen(),
                                ),
                          ),
                        ],
                      ),
                      GoRoute(
                        name: AppRouteNames.settingsSupport,
                        path: 'support',
                        pageBuilder: (context, state) => CupertinoPage<void>(
                          key: state.pageKey,
                          child: const SettingsSupportScreen(),
                        ),
                        routes: [
                          GoRoute(
                            name: AppRouteNames.settingsFaqCategory,
                            path: 'faq/:category',
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: SettingsFaqCategoryScreen(
                                    category: state.pathParameters['category']!,
                                  ),
                                ),
                            routes: [
                              GoRoute(
                                name: AppRouteNames.settingsFaqAnswer,
                                path: ':questionId',
                                pageBuilder: (context, state) =>
                                    CupertinoPage<void>(
                                      key: state.pageKey,
                                      child: SettingsFaqAnswerScreen(
                                        category:
                                            state.pathParameters['category']!,
                                        questionId:
                                            state.pathParameters['questionId']!,
                                      ),
                                    ),
                              ),
                            ],
                          ),
                          GoRoute(
                            name: AppRouteNames.settingsChat,
                            path: 'chat',
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: SettingsChatScreen(
                                    initialMessage: state.extra is String
                                        ? state.extra as String
                                        : null,
                                  ),
                                ),
                          ),
                          GoRoute(
                            name: AppRouteNames.settingsReport,
                            path: 'report',
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const SettingsReportScreen(),
                                ),
                            routes: [
                              GoRoute(
                                name: AppRouteNames.settingsReportApp,
                                path: 'app',
                                pageBuilder: (context, state) =>
                                    CupertinoPage<void>(
                                      key: state.pageKey,
                                      child:
                                          const SettingsReportAppFormScreen(),
                                    ),
                              ),
                              GoRoute(
                                name: AppRouteNames.settingsReportRoute,
                                path: 'route',
                                pageBuilder: (context, state) {
                                  final extra =
                                      state.extra as Map<String, Object?>?;
                                  return CupertinoPage<void>(
                                    key: state.pageKey,
                                    child: SettingsReportRouteFormScreen(
                                      prefilledRouteId:
                                          extra?['routeId'] as String?,
                                      prefilledRouteName:
                                          extra?['routeName'] as String?,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                          GoRoute(
                            name: AppRouteNames.settingsThanks,
                            path: 'thanks',
                            pageBuilder: (context, state) =>
                                CupertinoPage<void>(
                                  key: state.pageKey,
                                  child: const SettingsThanksScreen(),
                                ),
                          ),
                        ],
                      ),
                      GoRoute(
                        name: AppRouteNames.settingsTravelPlus,
                        path: 'travel-plus',
                        pageBuilder: (context, state) => CupertinoPage<void>(
                          key: state.pageKey,
                          child: const SettingsTravelPlusScreen(),
                        ),
                        routes: [
                          GoRoute(
                            name: AppRouteNames.settingsTravelPlusCheckout,
                            path: 'checkout',
                            pageBuilder: (context, state) {
                              final yearly =
                                  state.uri.queryParameters['yearly'] == 'true';
                              return CupertinoPage<void>(
                                key: state.pageKey,
                                child: SettingsTravelPlusCheckoutScreen(
                                  initialYearly: yearly,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

CustomTransitionPage<void> _appTransitionPage(
  GoRouterState state,
  Widget child,
) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: AppMotion.normal,
    reverseTransitionDuration: AppMotion.fast,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppMotion.standard,
        reverseCurve: Curves.easeInCubic,
      );
      if (reduceMotion) {
        return child;
      }
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.014),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
}

class _SessionListenable extends ChangeNotifier {
  _SessionListenable(Ref ref) {
    ref.listen<SessionState>(sessionProvider, (_, _) => notifyListeners());
  }
}
