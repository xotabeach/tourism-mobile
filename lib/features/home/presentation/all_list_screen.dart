import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tourism_mobile/core/design/app_colors.dart';
import 'package:tourism_mobile/core/design/app_spacing.dart';
import 'package:tourism_mobile/core/design/app_typography.dart';
import 'package:tourism_mobile/core/design/components/app_controls.dart';
import 'package:tourism_mobile/features/articles/application/articles_providers.dart';
import 'package:tourism_mobile/features/articles/domain/article.dart';
import 'package:tourism_mobile/features/articles/domain/articles_repository.dart';
import 'package:tourism_mobile/features/articles/presentation/widgets/article_card.dart';
import 'package:tourism_mobile/features/places/application/places_providers.dart';
import 'package:tourism_mobile/features/places/domain/place.dart';
import 'package:tourism_mobile/features/places/presentation/widgets/place_hero_card.dart';
import 'package:tourism_mobile/features/routes/application/routes_providers.dart';
import 'package:tourism_mobile/features/routes/domain/route.dart';
import 'package:tourism_mobile/features/routes/presentation/widgets/route_hero_card.dart';
import 'package:tourism_mobile/features/routes/presentation/widgets/route_menu_bubble.dart';
import 'package:tourism_mobile/features/search/presentation/in_place_search.dart';

/// What the Home feed (and this screen) is currently listing.
enum HomeListMode { routes, places, articles }

const _pageSize = 10;

/// Recommended catalog order is curated by the server. Explicit choices are
/// kept independently for each tab while this screen is open.
enum _SortOption {
  recommended('Рекомендуем', Icons.auto_awesome_outlined),
  dateNewest('Сначала новые', Icons.arrow_downward_rounded),
  dateOldest('Сначала старые', Icons.arrow_upward_rounded),
  popular('По популярности', Icons.local_fire_department_outlined),
  nameAsc('По названию (А–Я)', Icons.sort_by_alpha_rounded),
  nameDesc('По названию (Я–А)', Icons.sort_by_alpha_rounded);

  const _SortOption(this.label, this.icon);

  final String label;
  final IconData icon;

  /// Blogs retain their date/popularity choices; catalogs also offer curation.
  static List<_SortOption> forMode(HomeListMode mode) => switch (mode) {
    HomeListMode.articles => const [dateNewest, dateOldest, popular],
    _ => const [
      recommended,
      popular,
      dateNewest,
      dateOldest,
      nameAsc,
      nameDesc,
    ],
  };

  ArticleFeedSort get articleSort => switch (this) {
    _SortOption.dateOldest => ArticleFeedSort.oldest,
    _SortOption.popular => ArticleFeedSort.popular,
    _ => ArticleFeedSort.newest,
  };

  RouteCatalogSort get routeSort => switch (this) {
    _SortOption.recommended => RouteCatalogSort.defaultOrder,
    _SortOption.dateNewest => RouteCatalogSort.dateNewest,
    _SortOption.popular => RouteCatalogSort.popular,
    _SortOption.dateOldest => RouteCatalogSort.dateOldest,
    _SortOption.nameAsc => RouteCatalogSort.nameAsc,
    _SortOption.nameDesc => RouteCatalogSort.nameDesc,
  };

  PlaceCatalogSort get placeSort => switch (this) {
    _SortOption.recommended => PlaceCatalogSort.defaultOrder,
    _SortOption.dateNewest => PlaceCatalogSort.dateNewest,
    _SortOption.popular => PlaceCatalogSort.popular,
    _SortOption.dateOldest => PlaceCatalogSort.dateOldest,
    _SortOption.nameAsc => PlaceCatalogSort.nameAsc,
    _SortOption.nameDesc => PlaceCatalogSort.nameDesc,
  };
}

/// Full Маршруты/Локации list reached from Home's "Смотреть все". Unlike the
/// Home feed and the routes/places catalog tabs (which fetch everything in
/// one call), this screen paginates: 10 items per page, loading more as the
/// user scrolls near the bottom — the first incremental-fetch screen in the
/// app, since the catalog screens have no precedent for it yet.
class AllListScreen extends ConsumerStatefulWidget {
  const AllListScreen({required this.initialMode, super.key});

  static const routePath = 'all';

  final HomeListMode initialMode;

  @override
  ConsumerState<AllListScreen> createState() => _AllListScreenState();
}

class _AllListScreenState extends ConsumerState<AllListScreen> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: 'all-list-search');
  final _sortAnchorKey = GlobalKey();
  Timer? _searchDebounce;
  late HomeListMode _mode;
  final _sortByMode = <HomeListMode, _SortOption>{};

  _SortOption? get _sort => _sortByMode[_mode];
  _SortOption get _effectiveSort =>
      _sort ??
      (_mode == HomeListMode.articles
          ? _SortOption.dateNewest
          : _SortOption.recommended);
  final _routeItems = <RouteSummary>[];
  final _placeItems = <PlaceSummary>[];
  final _articleItems = <ArticleSummary>[];
  var _offset = 0;
  var _total = 0;
  var _loading = false;
  var _loadGeneration = 0;
  var _error = false;
  var _searchQuery = '';
  var _searchFocused = false;

  bool get _searchActive => _searchFocused || _searchQuery.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _scrollController.addListener(_onScroll);
    _searchFocus.addListener(() {
      if (mounted) {
        setState(() => _searchFocused = _searchFocus.hasFocus);
      }
    });
    unawaited(_loadNextPage());
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _searchDebounce?.cancel();
    _searchFocus.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) {
        return;
      }
      setState(() => _searchQuery = value.trim());
    });
  }

  /// Tapping a history row loses the field's focus immediately — applying
  /// the query through the debounce would let the search body flicker
  /// closed while `_searchQuery` is still empty, so it's set right away.
  void _applyHistoryQuery(String value) {
    _searchDebounce?.cancel();
    _searchController
      ..text = value
      ..selection = TextSelection.fromPosition(
        TextPosition(offset: value.length),
      );
    setState(() => _searchQuery = value.trim());
  }

  bool get _hasMore => switch (_mode) {
    HomeListMode.routes => _routeItems.length < _total,
    HomeListMode.places => _placeItems.length < _total,
    HomeListMode.articles => _articleItems.length < _total,
  };

  void _onScroll() {
    if (!_scrollController.hasClients || _loading || !_hasMore) {
      return;
    }
    final position = _scrollController.position;
    if (position.pixels + 200 >= position.maxScrollExtent) {
      unawaited(_loadNextPage());
    }
  }

  Future<void> _loadNextPage() async {
    final generation = _loadGeneration;
    final mode = _mode;
    final offset = _offset;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      if (mode == HomeListMode.routes) {
        final page = await ref
            .read(routesRepositoryProvider)
            .listRoutes(
              regionSlug: 'crimea',
              limit: _pageSize,
              offset: offset,
              sort: _sort?.routeSort ?? RouteCatalogSort.defaultOrder,
            );
        if (!mounted || generation != _loadGeneration || mode != _mode) return;
        setState(() {
          _routeItems.addAll(page.items);
          _total = page.total;
          _offset = _routeItems.length;
        });
      } else if (mode == HomeListMode.articles) {
        final page = await ref
            .read(articlesRepositoryProvider)
            .listArticles(
              limit: _pageSize,
              offset: offset,
              sort: _sort?.articleSort ?? ArticleFeedSort.newest,
            );
        if (!mounted || generation != _loadGeneration || mode != _mode) return;
        setState(() {
          _articleItems.addAll(page.items);
          _total = page.total;
          _offset = _articleItems.length;
        });
      } else {
        final page = await ref
            .read(placesRepositoryProvider)
            .listPlaces(
              regionSlug: 'crimea',
              limit: _pageSize,
              offset: offset,
              sort: _sort?.placeSort ?? PlaceCatalogSort.defaultOrder,
            );
        if (!mounted || generation != _loadGeneration || mode != _mode) return;
        setState(() {
          _placeItems.addAll(page.items);
          _total = page.total;
          _offset = _placeItems.length;
        });
      }
    } on Object {
      if (mounted && generation == _loadGeneration && mode == _mode) {
        setState(() => _error = true);
      }
    } finally {
      if (mounted && generation == _loadGeneration && mode == _mode) {
        setState(() => _loading = false);
      }
    }
  }

  void _switchMode(HomeListMode mode) {
    if (mode == _mode) return;
    _searchDebounce?.cancel();
    _searchController.clear();
    _loadGeneration++;
    setState(() {
      _mode = mode;
      _routeItems.clear();
      _placeItems.clear();
      _articleItems.clear();
      _offset = 0;
      _total = 0;
      _error = false;
      _searchQuery = '';
    });
    unawaited(_loadNextPage());
  }

  /// Полная перезагрузка списка с первой страницы — для «потянуть вниз».
  Future<void> _refresh() async {
    _loadGeneration++;
    setState(() {
      _routeItems.clear();
      _placeItems.clear();
      _articleItems.clear();
      _offset = 0;
      _total = 0;
      _error = false;
      _loading = false;
    });
    await _loadNextPage();
  }

  void _changeSort(_SortOption? option) {
    if (option == _sort) return;
    _loadGeneration++;
    setState(() {
      if (option == null) {
        _sortByMode.remove(_mode);
      } else {
        _sortByMode[_mode] = option;
      }
      _routeItems.clear();
      _placeItems.clear();
      _articleItems.clear();
      _offset = 0;
      _total = 0;
      _error = false;
    });
    unawaited(_loadNextPage());
  }

  void _openSort() {
    unawaited(
      showRouteMenuBubble(
        context: context,
        anchorKey: _sortAnchorKey,
        actions: [
          for (final option in _SortOption.forMode(_mode))
            RouteMenuAction(
              icon: option.icon,
              label: option.label,
              selected: _effectiveSort == option,
              onSelected: () => _changeSort(_sort == option ? null : option),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(articleContentRevisionProvider, (_, _) {
      if (_mode == HomeListMode.articles) unawaited(_refresh());
    });
    final itemCount = switch (_mode) {
      HomeListMode.routes => _routeItems.length,
      HomeListMode.places => _placeItems.length,
      HomeListMode.articles => _articleItems.length,
    };

    return Scaffold(
      backgroundColor: AppColors.mist,
      appBar: AppBar(
        backgroundColor: AppColors.mist,
        elevation: 0,
        title: Text(switch (_mode) {
          HomeListMode.routes => 'Маршруты',
          HomeListMode.places => 'Локации',
          HomeListMode.articles => 'Блоги',
        }, style: AppTypography.sectionTitle),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              4,
              AppSpacing.page,
              14,
            ),
            child: Column(
              children: [
                AppSegmentedToggle(
                  labels: const ['Маршруты', 'Локации', 'Блоги'],
                  selected: switch (_mode) {
                    HomeListMode.routes => 'Маршруты',
                    HomeListMode.places => 'Локации',
                    HomeListMode.articles => 'Блоги',
                  },
                  onSelected: (label) => _switchMode(switch (label) {
                    'Маршруты' => HomeListMode.routes,
                    'Локации' => HomeListMode.places,
                    _ => HomeListMode.articles,
                  }),
                ),
                const SizedBox(height: 14),
                AppSearchFilterRow(
                  showFilterButton: !_searchActive,
                  filterButtonKey: _sortAnchorKey,
                  filterSemanticLabel: 'Сортировка',
                  filterApplied:
                      _effectiveSort !=
                      (_mode == HomeListMode.articles
                          ? _SortOption.dateNewest
                          : _SortOption.recommended),
                  onFilterTap: _openSort,
                  hintText: switch (_mode) {
                    HomeListMode.routes => 'Искать маршруты',
                    HomeListMode.places => 'Искать локации',
                    HomeListMode.articles => 'Искать блоги',
                  },
                  controller: _searchController,
                  focusNode: _searchFocus,
                  onSearchChanged: _onSearchChanged,
                  onSearchClear: () {
                    _searchDebounce?.cancel();
                    setState(() => _searchQuery = '');
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _searchActive
                ? SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      0,
                      AppSpacing.page,
                      AppSpacing.shellBottomContent,
                    ),
                    child: InPlaceSearchBody(
                      query: _searchQuery,
                      scope: switch (_mode) {
                        HomeListMode.routes => SearchScope.routes,
                        HomeListMode.places => SearchScope.places,
                        HomeListMode.articles => SearchScope.articles,
                      },
                      onQueryFromHistory: _applyHistoryQuery,
                    ),
                  )
                : itemCount == 0 && _loading
                ? const Center(child: CircularProgressIndicator())
                : itemCount == 0 && _error
                ? Center(
                    child: TextButton.icon(
                      onPressed: () => unawaited(_loadNextPage()),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Не удалось загрузить, повторить'),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView.builder(
                      controller: _scrollController,
                      physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.page,
                        0,
                        AppSpacing.page,
                        AppSpacing.shellBottomContent,
                      ),
                      itemCount: itemCount + (_hasMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index >= itemCount) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: switch (_mode) {
                            HomeListMode.routes => RouteHeroCard(
                              route: _routeItems[index],
                              height: 304,
                            ),
                            HomeListMode.places => PlaceHeroCard(
                              place: _placeItems[index],
                            ),
                            HomeListMode.articles => ArticleCard(
                              article: _articleItems[index],
                            ),
                          },
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
