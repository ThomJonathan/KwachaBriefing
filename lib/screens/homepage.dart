import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:newapp/models/article.dart';
import 'package:newapp/screens/bookmark.dart';
import 'package:newapp/screens/categories.dart';
import 'package:newapp/screens/profile.dart';
import 'package:newapp/screens/readNews.dart';
import 'package:newapp/screens/search.dart';
import 'package:newapp/services/local_news_store.dart';
import 'package:newapp/services/news_api.dart';
import 'package:newapp/services/news_repository.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:newapp/widgets/article_image.dart';
import 'package:newapp/widgets/news_list_tile.dart';
import 'package:newapp/widgets/source_badge.dart';
import 'package:newapp/widgets/top_story_card.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.apiService,
    this.store,
  });

  /// Optional overrides used by tests; default to the live Neon backend and
  /// `SharedPreferences`-backed local store.
  final NewsApiService? apiService;
  final LocalNewsStore? store;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const double _desktopBreakpoint = 900;

  static const List<({String slug, String label})> _categories = [
    (slug: 'latest', label: 'Latest'),
    (slug: 'national', label: 'National'),
    (slug: 'politics', label: 'Politics'),
    (slug: 'business', label: 'Business'),
    (slug: 'sports', label: 'Sports'),
    (slug: 'entertainment', label: 'Entertainment'),
    (slug: 'culture', label: 'Culture'),
    (slug: 'technology', label: 'Technology'),
    (slug: 'international', label: 'International'),
  ];

  static const List<({String label, IconData icon, IconData activeIcon})>
      _navItems = [
    (
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    (
      label: 'Categories',
      icon: Icons.grid_view_outlined,
      activeIcon: Icons.grid_view_rounded,
    ),
    (
      label: 'Search',
      icon: Icons.search_rounded,
      activeIcon: Icons.search_rounded,
    ),
    (
      label: 'Bookmarks',
      icon: Icons.bookmark_border_rounded,
      activeIcon: Icons.bookmark_rounded,
    ),
    (
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  late final NewsApiService _api;
  late final NewsRepository _repository;
  late final LocalNewsStore _store;
  late final bool _ownsApi;
  late final bool _ownsStore;

  final ScrollController _homeScrollController = ScrollController();

  int _navIndex = 0;
  String _selectedCategory = 'latest';

  List<Article> _allArticles = [];
  List<Article> _feedArticles = [];
  DateTime? _cursorPublished;
  int? _cursorId;

  int? _lilongweTempC;
  bool _initialLoading = true;
  bool _quietRefreshing = false;
  bool _categoryLoading = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _ownsApi = widget.apiService == null;
    _api = widget.apiService ?? NewsApiService();
    _repository = NewsRepository(api: _api);
    _ownsStore = widget.store == null;
    _store = widget.store ?? LocalNewsStore();

    _homeScrollController.addListener(_onHomeScroll);

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );

    _bootstrapHome();
    _loadWeather();
  }

  @override
  void dispose() {
    _homeScrollController.removeListener(_onHomeScroll);
    _homeScrollController.dispose();
    if (_ownsApi) _api.dispose();
    if (_ownsStore) _store.dispose();
    super.dispose();
  }

  void _onHomeScroll() {
    if (_navIndex != 0 || _loadingMore || !_hasMore || _categoryLoading) return;
    if (!_homeScrollController.hasClients) return;
    final pos = _homeScrollController.position;
    if (pos.pixels >=
        pos.maxScrollExtent - NewsFeedBudget.scrollTriggerDistancePx) {
      _loadMore();
    }
  }

  Future<void> _bootstrapHome() async {
    await _store.init();
    if (!mounted) return;

    // Show cached batch immediately when available, then refresh quietly.
    if (_store.cachedHome.isNotEmpty) {
      setState(() {
        _allArticles = _store.cachedHome;
        _feedArticles = _store.cachedHome;
        _cursorPublished = _store.cachedHome.last.publishedAt;
        _cursorId = _store.cachedHome.last.articleId;
        _initialLoading = false;
        _quietRefreshing = true;
      });
    }

    await _loadInitial(quiet: _store.cachedHome.isNotEmpty);
  }

  Future<void> _loadWeather() async {
    final temp = await _api.fetchLilongweTempC();
    if (!mounted || temp == null) return;
    setState(() => _lilongweTempC = temp);
  }

  Future<void> _loadInitial({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _initialLoading = _allArticles.isEmpty;
        _errorMessage = null;
      });
    }

    try {
      final page = await _repository.fetchPage(
        category: _selectedCategory == 'latest' ? null : _selectedCategory,
        limit: NewsFeedBudget.initialBatchSize,
      );
      if (!mounted) return;

      List<Article> heroPool = page.items;
      if (_selectedCategory != 'latest' && _allArticles.isEmpty) {
        final latestPage = await _repository.fetchPage(
          limit: NewsFeedBudget.initialBatchSize,
        );
        if (!mounted) return;
        heroPool = latestPage.items;
      }

      if (_selectedCategory == 'latest' && page.items.isNotEmpty) {
        await _store.saveHomeCache(page.items);
      }

      if (!mounted) return;
      setState(() {
        if (_selectedCategory == 'latest' || _allArticles.isEmpty) {
          _allArticles = heroPool;
        }
        _feedArticles = page.items;
        _hasMore = page.hasMore;
        _cursorPublished = page.nextBeforePublished;
        _cursorId = page.nextBeforeId;
        _initialLoading = false;
        _quietRefreshing = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        // Keep cached stories visible if a quiet background refresh fails.
        if (_feedArticles.isEmpty) {
          _errorMessage = e.toString();
        }
        _initialLoading = false;
        _quietRefreshing = false;
      });
    }
  }

  Future<void> _selectCategory(String slug) async {
    if (_selectedCategory == slug && _feedArticles.isNotEmpty) return;

    setState(() {
      _selectedCategory = slug;
      _categoryLoading = true;
      _errorMessage = null;
    });

    try {
      final page = await _repository.fetchPage(
        category: slug == 'latest' ? null : slug,
        limit: NewsFeedBudget.initialBatchSize,
      );
      if (!mounted || _selectedCategory != slug) return;

      if (slug == 'latest' && page.items.isNotEmpty) {
        await _store.saveHomeCache(page.items);
      }

      if (!mounted || _selectedCategory != slug) return;
      setState(() {
        if (slug == 'latest') {
          _allArticles = page.items;
        }
        _feedArticles = page.items;
        _hasMore = page.hasMore;
        _cursorPublished = page.nextBeforePublished;
        _cursorId = page.nextBeforeId;
        _categoryLoading = false;
      });
    } catch (e) {
      if (!mounted || _selectedCategory != slug) return;
      setState(() {
        _errorMessage = e.toString();
        _categoryLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _feedArticles.isEmpty) return;
    if (_feedArticles.length >= NewsFeedBudget.maxMemoryItems) {
      setState(() => _hasMore = false);
      return;
    }

    final beforePub = _cursorPublished ?? _feedArticles.last.publishedAt;
    final beforeId = _cursorId ?? _feedArticles.last.articleId;

    setState(() => _loadingMore = true);
    try {
      final page = await _repository.fetchPage(
        category: _selectedCategory == 'latest' ? null : _selectedCategory,
        beforePublished: beforePub,
        beforeId: beforeId,
        limit: NewsFeedBudget.nextPageBatchSize,
      );
      if (!mounted) return;

      final merged = NewsRepository.mergeBounded(_feedArticles, page.items);
      setState(() {
        _feedArticles = merged;
        _hasMore =
            page.hasMore && merged.length < NewsFeedBudget.maxMemoryItems;
        _cursorPublished = page.nextBeforePublished;
        _cursorId = page.nextBeforeId;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  Article? get _topStory {
    final pool = _allArticles.isNotEmpty ? _allArticles : _feedArticles;
    if (pool.isEmpty) return null;
    return pool.firstWhere((a) => a.hasImage, orElse: () => pool.first);
  }

  List<Article> get _latestFeed {
    final top = _topStory;
    if (_selectedCategory == 'latest' && top != null) {
      return _feedArticles
          .where((a) => a.articleId != top.articleId)
          .toList();
    }
    return _feedArticles;
  }

  String _greetingText(DateTime now) {
    final hour = now.hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  void _openArticle(Article article) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArticleDetailScreen(
          article: article,
          store: _store,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= _desktopBreakpoint;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: isDesktop
          ? PreferredSize(
              preferredSize: const Size.fromHeight(64),
              child: _buildDesktopTopNav(),
            )
          : PreferredSize(
              preferredSize: const Size.fromHeight(54),
              child: _buildMobileTopBar(),
            ),
      body: _buildTabBody(isDesktop: isDesktop, width: width),
      bottomNavigationBar: isDesktop ? null : _buildMobileBottomNav(),
    );
  }

  Widget _buildTabBody({required bool isDesktop, required double width}) {
    switch (_navIndex) {
      case 0:
        return ListenableBuilder(
          listenable: _store,
          builder: (_, _) =>
              _buildHomeBody(isDesktop: isDesktop, width: width),
        );
      case 1:
        return CategoriesTab(
          repository: _repository,
          store: _store,
          onOpenArticle: _openArticle,
          isDesktop: isDesktop,
        );
      case 2:
        return SearchTab(
          repository: _repository,
          store: _store,
          onOpenArticle: _openArticle,
          isDesktop: isDesktop,
        );
      case 3:
        return BookmarksTab(
          store: _store,
          onOpenArticle: _openArticle,
          isDesktop: isDesktop,
        );
      case 4:
        return ProfileTab(
          store: _store,
          isDesktop: isDesktop,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  // ---------------------------------------------------------------------------
  // Navigation chrome (Desktop top nav + Mobile top bar & bottom nav)
  // ---------------------------------------------------------------------------

  Widget _buildBrandLockup({bool compact = false}) {
    final tileSize = compact ? 28.0 : 34.0;
    return InkWell(
      onTap: () => setState(() => _navIndex = 0),
      borderRadius: BorderRadius.circular(6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: tileSize,
            height: tileSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.red,
              borderRadius: BorderRadius.circular(compact ? 5 : 6),
            ),
            child: Text(
              'K',
              style: AppText.serif(
                compact ? 17 : 20,
                weight: FontWeight.w700,
                color: Colors.white,
                height: 1,
              ),
            ),
          ),
          SizedBox(width: compact ? 8 : 10),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'KWACHA',
                style: AppText.serif(
                  compact ? 12 : 13.5,
                  weight: FontWeight.w700,
                  color: AppColors.ink,
                  height: 1,
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'BRIEFING',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: compact ? 7.5 : 8.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2.6,
                  height: 1,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopTopNav() {
    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: AppColors.hairline, width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Row(
        children: [
          _buildBrandLockup(),
          const SizedBox(width: 24),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(_navItems.length, (i) {
                    final item = _navItems[i];
                    final active = _navIndex == i;
                    return InkWell(
                      onTap: () => setState(() => _navIndex = i),
                      child: Container(
                        height: 63,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color:
                                  active ? AppColors.red : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              active ? item.activeIcon : item.icon,
                              size: 18,
                              color: active ? AppColors.red : AppColors.muted,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              item.label,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight:
                                    active ? FontWeight.w600 : FontWeight.w500,
                                color:
                                    active ? AppColors.red : AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          IconButton(
            tooltip: 'Refresh news',
            onPressed: _loadInitial,
            icon: const Icon(
              Icons.language_outlined,
              size: 20,
              color: AppColors.inkSoft,
            ),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                tooltip: 'Latest updates',
                onPressed: _loadInitial,
                icon: const Icon(
                  Icons.notifications_none_rounded,
                  size: 21,
                  color: AppColors.inkSoft,
                ),
              ),
              Positioned(
                right: 10,
                top: 10,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: AppColors.red,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: () => setState(() => _navIndex = 4),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.redSoft,
                shape: BoxShape.circle,
              ),
              child: const Text(
                'KB',
                style: TextStyle(
                  color: AppColors.red,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileTopBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: AppColors.hairline, width: 1),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 52,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _buildBrandLockup(compact: true),
                const Spacer(),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _loadInitial,
                  icon: const Icon(
                    Icons.notifications_none_rounded,
                    size: 21,
                    color: AppColors.inkSoft,
                  ),
                ),
                InkWell(
                  onTap: () => setState(() => _navIndex = 4),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.redSoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Text(
                      'KB',
                      style: TextStyle(
                        color: AppColors.red,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileBottomNav() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: AppColors.hairline, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: List.generate(_navItems.length, (i) {
              final item = _navItems[i];
              final active = _navIndex == i;
              return Expanded(
                child: InkWell(
                  onTap: () => setState(() => _navIndex = i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        active ? item.activeIcon : item.icon,
                        size: 22,
                        color: active ? AppColors.red : AppColors.muted,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight:
                              active ? FontWeight.w600 : FontWeight.w500,
                          color: active ? AppColors.red : AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Home Feed Body
  // ---------------------------------------------------------------------------

  Widget _buildHomeBody({required bool isDesktop, required double width}) {
    if (_initialLoading) {
      return _buildLoadingSkeleton(isDesktop: isDesktop);
    }

    if (_errorMessage != null && _feedArticles.isEmpty && _allArticles.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.wifi_off_rounded,
                  size: 36,
                  color: AppColors.muted,
                ),
                const SizedBox(height: 12),
                Text(
                  'Unable to load today\'s briefing',
                  textAlign: TextAlign.center,
                  style: AppText.serif(22, weight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.red,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _loadInitial,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final horizontalPadding = isDesktop ? 32.0 : 16.0;

    return RefreshIndicator(
      color: AppColors.red,
      onRefresh: () => _loadInitial(quiet: true),
      child: SingleChildScrollView(
        controller: _homeScrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          isDesktop ? 28 : 18,
          horizontalPadding,
          isDesktop ? 48 : 28,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1220),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildGreetingHeader(isDesktop: isDesktop),
                SizedBox(height: isDesktop ? 24 : 18),
                if (isDesktop)
                  _buildDesktopColumns()
                else
                  _buildMobileFlow(width: width),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGreetingHeader({required bool isDesktop}) {
    final now = DateTime.now();
    final dateLabel = DateFormat('EEEE, d MMMM').format(now).toUpperCase();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dateLabel,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.3,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _greetingText(now),
                style: AppText.serif(
                  isDesktop ? 34 : 28,
                  weight: FontWeight.w700,
                  color: AppColors.ink,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Lilongwe',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (_lilongweTempC != null) ...[
                const SizedBox(width: 6),
                Text(
                  '$_lilongweTempC°',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  ({List<Article> left, List<Article> right}) _getBalancedFeedSplit(
      List<Article> feed) {
    final left = <Article>[];
    final right = <Article>[];
    for (int i = 0; i < feed.length; i++) {
      if (i % 2 == 0) {
        left.add(feed[i]);
      } else {
        right.add(feed[i]);
      }
    }
    return (left: left, right: right);
  }

  Widget _buildSubFeaturedCard(Article article) {
    final isBookmarked = _store.isBookmarked(article.articleId);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openArticle(article),
        borderRadius: BorderRadius.circular(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: AspectRatio(
                aspectRatio: 1.6,
                child: ArticleImage(
                  imageUrl: article.imageUrl,
                  sourceSlug: article.sourceSlug,
                  sourceName: article.sourceName,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              article.categoryLabel,
              style: const TextStyle(
                color: AppColors.red,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              article.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.serif(
                15,
                weight: FontWeight.w700,
                color: AppColors.ink,
                height: 1.22,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                SourceBadge(
                  sourceSlug: article.sourceSlug,
                  sourceName: article.sourceName,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${article.sourceName}  •  ${article.relativeTime()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                InkResponse(
                  onTap: () => _store.toggleBookmark(article),
                  radius: 16,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      isBookmarked
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 17,
                      color: isBookmarked ? AppColors.red : AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubFeaturedGrid(List<Article> articles) {
    if (articles.isEmpty) return const SizedBox.shrink();

    final pairs = <List<Article>>[];
    for (var i = 0; i < articles.length; i += 2) {
      pairs.add(
        articles.sublist(
          i,
          (i + 2 < articles.length) ? i + 2 : articles.length,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 28),
        _buildSectionHeader(
          title: 'Featured stories',
          trailing: const SizedBox.shrink(),
        ),
        const SizedBox(height: 14),
        for (int r = 0; r < pairs.length; r++) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildSubFeaturedCard(pairs[r][0]),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: pairs[r].length > 1
                    ? _buildSubFeaturedCard(pairs[r][1])
                    : const SizedBox.shrink(),
              ),
            ],
          ),
          if (r < pairs.length - 1) const SizedBox(height: 20),
        ],
      ],
    );
  }

  Widget _buildDesktopColumns() {
    final top = _topStory;
    final feed = _latestFeed;
    final split = _getBalancedFeedSplit(feed);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 11,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    title: 'Top story',
                    trailing: Text(
                      _quietRefreshing
                          ? 'Refreshing…'
                          : (top != null ? 'Updated ${top.relativeTime()}' : ''),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (top != null)
                    TopStoryCard(
                      article: top,
                      aspectRatio: 1.24,
                      onTap: () => _openArticle(top),
                    ),
                  if (split.left.isNotEmpty) _buildSubFeaturedGrid(split.left),
                ],
              ),
            ),
            const SizedBox(width: 32),
            Expanded(
              flex: 9,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildCategoryPills(),
                  const SizedBox(height: 18),
                  _buildSectionHeader(
                    title: 'Latest news',
                    trailing: InkWell(
                      onTap: () => setState(() => _navIndex = 1),
                      borderRadius: BorderRadius.circular(4),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Text(
                          'View all',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.red,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildLatestNewsList(
                    feed: split.right,
                    compact: false,
                    showLoadMore: false,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (_loadingMore || _hasMore) ...[
          const SizedBox(height: 24),
          if (_loadingMore)
            const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: AppColors.red,
                ),
              ),
            )
          else if (_hasMore)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink,
                  side: const BorderSide(color: AppColors.hairline),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _loadMore,
                child: const Text(
                  'Load more stories',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildMobileFlow({required double width}) {
    final top = _topStory;
    final feed = _latestFeed;
    final heroRatio = width < 380 ? 1.08 : 1.16;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          title: 'Top story',
          trailing: Text(
            _quietRefreshing
                ? 'Refreshing…'
                : (top != null ? 'Updated ${top.relativeTime()}' : ''),
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (top != null)
          TopStoryCard(
            article: top,
            aspectRatio: heroRatio,
            onTap: () => _openArticle(top),
          ),
        const SizedBox(height: 18),
        _buildCategoryPills(),
        const SizedBox(height: 18),
        _buildSectionHeader(
          title: 'Latest news',
          trailing: InkWell(
            onTap: () => setState(() => _navIndex = 1),
            borderRadius: BorderRadius.circular(4),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                'View all',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.red,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        _buildLatestNewsList(feed: feed, compact: true),
      ],
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required Widget trailing,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            title,
            style: AppText.serif(
              20,
              weight: FontWeight.w700,
              color: AppColors.ink,
              height: 1.15,
            ),
          ),
        ),
        trailing,
      ],
    );
  }

  Widget _buildCategoryPills() {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = _categories[index];
          final selected = _selectedCategory == cat.slug;
          return InkWell(
            onTap: () => _selectCategory(cat.slug),
            borderRadius: BorderRadius.circular(999),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? AppColors.ink : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected ? AppColors.ink : AppColors.hairline,
                ),
              ),
              child: Text(
                cat.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: selected ? Colors.white : AppColors.inkSoft,
                  height: 1.1,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLatestNewsList({
    required List<Article> feed,
    required bool compact,
    bool showLoadMore = true,
  }) {
    if (_categoryLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: AppColors.red,
            ),
          ),
        ),
      );
    }

    if (feed.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.paper,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.hairline),
        ),
        child: const Text(
          'No stories available in this category yet.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontSize: 13.5),
        ),
      );
    }

    return Column(
      children: [
        for (int i = 0; i < feed.length; i++) ...[
          NewsListTile(
            article: feed[i],
            compact: compact,
            isBookmarked: _store.isBookmarked(feed[i].articleId),
            onTap: () => _openArticle(feed[i]),
            onToggleBookmark: () => _store.toggleBookmark(feed[i]),
          ),
          if (i < feed.length - 1)
            const Divider(height: 1, thickness: 1, color: AppColors.hairline),
        ],
        if (showLoadMore) ...[
          if (_loadingMore)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: AppColors.red,
                  ),
                ),
              ),
            )
          else if (_hasMore) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink,
                  side: const BorderSide(color: AppColors.hairline),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _loadMore,
                child: const Text(
                  'Load more stories',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildLoadingSkeleton({required bool isDesktop}) {
    final horizontalPadding = isDesktop ? 32.0 : 16.0;
    Widget box({double? width, required double height, double radius = 8}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFF1EEE8),
          borderRadius: BorderRadius.circular(radius),
        ),
      );
    }

    final listSkeleton = Column(
      children: List.generate(
        5,
        (i) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    box(width: 72, height: 10, radius: 3),
                    const SizedBox(height: 8),
                    box(height: 16, radius: 4),
                    const SizedBox(height: 6),
                    box(width: 200, height: 16, radius: 4),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              box(width: 100, height: 74, radius: 8),
            ],
          ),
        ),
      ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        isDesktop ? 28 : 18,
        horizontalPadding,
        28,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              box(width: 120, height: 12, radius: 4),
              const SizedBox(height: 8),
              box(width: 220, height: 30, radius: 6),
              const SizedBox(height: 22),
              if (isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 11,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: 1.24,
                            child: box(height: 440, radius: 14),
                          ),
                          const SizedBox(height: 28),
                          box(width: 140, height: 18, radius: 4),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    box(height: 120, radius: 10),
                                    const SizedBox(height: 8),
                                    box(width: 60, height: 10, radius: 3),
                                    const SizedBox(height: 6),
                                    box(height: 14, radius: 4),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 18),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    box(height: 120, radius: 10),
                                    const SizedBox(height: 8),
                                    box(width: 60, height: 10, radius: 3),
                                    const SizedBox(height: 6),
                                    box(height: 14, radius: 4),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 32),
                    Expanded(flex: 9, child: listSkeleton),
                  ],
                )
              else ...[
                AspectRatio(
                  aspectRatio: 1.16,
                  child: box(height: 300, radius: 14),
                ),
                const SizedBox(height: 18),
                listSkeleton,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
