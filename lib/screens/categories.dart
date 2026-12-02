import 'package:flutter/material.dart';
import 'package:newapp/models/article.dart';
import 'package:newapp/services/local_news_store.dart';
import 'package:newapp/services/news_repository.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:newapp/widgets/news_list_tile.dart';

/// Topic discovery tab. Lazy-loads a category feed only when a topic is tapped
/// and paginates with cursor pagination on scroll.
class CategoriesTab extends StatefulWidget {
  const CategoriesTab({
    super.key,
    required this.repository,
    required this.store,
    required this.onOpenArticle,
    required this.isDesktop,
  });

  final NewsRepository repository;
  final LocalNewsStore store;
  final void Function(Article) onOpenArticle;
  final bool isDesktop;

  @override
  State<CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<CategoriesTab> {
  static const List<({String slug, String label, String subtitle})> _topics = [
    (
      slug: 'national',
      label: 'National',
      subtitle: 'Communities, infrastructure & public affairs',
    ),
    (
      slug: 'politics',
      label: 'Politics',
      subtitle: 'Parliament, policy & governance',
    ),
    (
      slug: 'business',
      label: 'Business',
      subtitle: 'Markets, kwacha, trade & economy',
    ),
    (
      slug: 'sports',
      label: 'Sports',
      subtitle: 'Flames, Super League & athletics',
    ),
    (
      slug: 'entertainment',
      label: 'Entertainment',
      subtitle: 'Music, festivals & arts',
    ),
    (
      slug: 'culture',
      label: 'Culture',
      subtitle: 'Heritage, traditions & lifestyle',
    ),
    (
      slug: 'technology',
      label: 'Technology',
      subtitle: 'Innovation, telecoms & digital',
    ),
    (
      slug: 'international',
      label: 'International',
      subtitle: 'Regional & global headlines',
    ),
  ];

  final ScrollController _scrollController = ScrollController();

  String? _activeSlug;
  List<Article> _articles = [];
  DateTime? _cursorPublished;
  int? _cursorId;
  bool _hasMore = false;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_activeSlug == null || _loadingMore || !_hasMore) return;
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >=
        pos.maxScrollExtent - NewsFeedBudget.scrollTriggerDistancePx) {
      _loadMore();
    }
  }

  Future<void> _openTopic(String slug) async {
    setState(() {
      _activeSlug = slug;
      _loading = true;
      _error = null;
      _articles = [];
      _cursorPublished = null;
      _cursorId = null;
      _hasMore = false;
    });

    try {
      final page = await widget.repository.fetchPage(
        category: slug,
        limit: NewsFeedBudget.initialBatchSize,
      );
      if (!mounted || _activeSlug != slug) return;
      setState(() {
        _articles = page.items;
        _hasMore = page.hasMore;
        _cursorPublished = page.nextBeforePublished;
        _cursorId = page.nextBeforeId;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || _activeSlug != slug) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final slug = _activeSlug;
    if (slug == null || _loadingMore || !_hasMore) return;
    if (_articles.length >= NewsFeedBudget.maxMemoryItems) {
      setState(() => _hasMore = false);
      return;
    }

    setState(() => _loadingMore = true);
    try {
      final page = await widget.repository.fetchPage(
        category: slug,
        beforePublished: _cursorPublished,
        beforeId: _cursorId,
        limit: NewsFeedBudget.nextPageBatchSize,
      );
      if (!mounted || _activeSlug != slug) return;
      final merged = NewsRepository.mergeBounded(_articles, page.items);
      setState(() {
        _articles = merged;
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

  @override
  Widget build(BuildContext context) {
    final horizontalPadding = widget.isDesktop ? 32.0 : 16.0;

    if (_activeSlug == null) {
      return SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: 24,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Categories',
                  style: AppText.serif(28, weight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Select a topic to load stories on demand.',
                  style: TextStyle(fontSize: 13.5, color: AppColors.muted),
                ),
                const SizedBox(height: 20),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 680 ? 2 : 1;
                    final itemWidth =
                        (constraints.maxWidth - (cols - 1) * 14) / cols;
                    return Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: [
                        for (final topic in _topics)
                          SizedBox(
                            width: itemWidth,
                            child: InkWell(
                              onTap: () => _openTopic(topic.slug),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.hairline),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            topic.label,
                                            style: AppText.serif(
                                              20,
                                              weight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            topic.subtitle,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              color: AppColors.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 16,
                                      color: AppColors.red,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );
    }

    final topic = _topics.firstWhere((t) => t.slug == _activeSlug);

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => RefreshIndicator(
        color: AppColors.red,
        onRefresh: () => _openTopic(topic.slug),
        child: SingleChildScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: 20,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: () => setState(() => _activeSlug = null),
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.arrow_back_rounded,
                            size: 18,
                            color: AppColors.red,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'All categories',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.red,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    topic.label,
                    style: AppText.serif(28, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: CircularProgressIndicator(color: AppColors.red),
                      ),
                    )
                  else if (_error != null)
                    Text(
                      _error!,
                      style: const TextStyle(color: AppColors.red),
                    )
                  else if (_articles.isEmpty)
                    const Text(
                      'No articles in this category yet.',
                      style: TextStyle(color: AppColors.muted),
                    )
                  else ...[
                    for (int i = 0; i < _articles.length; i++) ...[
                      NewsListTile(
                        article: _articles[i],
                        compact: !widget.isDesktop,
                        isBookmarked:
                            widget.store.isBookmarked(_articles[i].articleId),
                        onTap: () => widget.onOpenArticle(_articles[i]),
                        onToggleBookmark: () =>
                            widget.store.toggleBookmark(_articles[i]),
                      ),
                      if (i < _articles.length - 1)
                        const Divider(height: 1, color: AppColors.hairline),
                    ],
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
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
