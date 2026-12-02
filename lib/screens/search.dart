import 'dart:async';

import 'package:flutter/material.dart';
import 'package:newapp/models/article.dart';
import 'package:newapp/services/local_news_store.dart';
import 'package:newapp/services/news_repository.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:newapp/widgets/news_list_tile.dart';

/// Debounced full-text search across Malawian newsrooms with cursor pagination
/// and locally persisted recent searches.
class SearchTab extends StatefulWidget {
  const SearchTab({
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
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  Timer? _debounce;
  String _activeQuery = '';
  List<Article> _results = [];
  DateTime? _cursorPublished;
  int? _cursorId;
  bool _hasMore = false;
  bool _searching = false;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_activeQuery.isEmpty || _loadingMore || !_hasMore) return;
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >=
        pos.maxScrollExtent - NewsFeedBudget.scrollTriggerDistancePx) {
      _loadMore();
    }
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _activeQuery = '';
        _results = [];
        _hasMore = false;
        _searching = false;
        _error = null;
      });
      return;
    }

    _debounce = Timer(NewsFeedBudget.searchDebounce, () {
      _runSearch(trimmed, saveRecent: false);
    });
  }

  Future<void> _runSearch(String query, {bool saveRecent = true}) async {
    final clean = query.trim();
    if (clean.isEmpty) return;

    if (saveRecent) {
      await widget.store.addRecentSearch(clean);
    }

    setState(() {
      _activeQuery = clean;
      _searching = true;
      _error = null;
      _cursorPublished = null;
      _cursorId = null;
    });

    try {
      final page = await widget.repository.fetchPage(
        query: clean,
        limit: NewsFeedBudget.initialBatchSize,
      );
      if (!mounted || _activeQuery != clean) return;

      if (page.items.isNotEmpty) {
        widget.store.addRecentSearch(clean);
      }

      setState(() {
        _results = page.items;
        _hasMore = page.hasMore;
        _cursorPublished = page.nextBeforePublished;
        _cursorId = page.nextBeforeId;
        _searching = false;
      });
    } catch (e) {
      if (!mounted || _activeQuery != clean) return;
      setState(() {
        _error = e.toString();
        _searching = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _activeQuery.isEmpty) return;
    if (_results.length >= NewsFeedBudget.maxMemoryItems) {
      setState(() => _hasMore = false);
      return;
    }

    setState(() => _loadingMore = true);
    try {
      final page = await widget.repository.fetchPage(
        query: _activeQuery,
        beforePublished: _cursorPublished,
        beforeId: _cursorId,
        limit: NewsFeedBudget.nextPageBatchSize,
      );
      if (!mounted) return;
      final merged = NewsRepository.mergeBounded(_results, page.items);
      setState(() {
        _results = merged;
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

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final recent = widget.store.recentSearches;
        return SingleChildScrollView(
          controller: _scrollController,
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: 24,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Search',
                    style: AppText.serif(28, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _controller,
                    onChanged: _onQueryChanged,
                    onSubmitted: (v) {
                      _debounce?.cancel();
                      _runSearch(v);
                    },
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search headlines, topics, or keywords…',
                      hintStyle: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 14,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: AppColors.muted,
                      ),
                      suffixIcon: _controller.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                color: AppColors.muted,
                                size: 20,
                              ),
                              onPressed: () {
                                _controller.clear();
                                _onQueryChanged('');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: AppColors.paper,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.hairline),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.ink),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_activeQuery.isEmpty) ...[
                    if (recent.isNotEmpty) ...[
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'RECENT SEARCHES',
                              style: AppText.label,
                            ),
                          ),
                          TextButton(
                            onPressed: widget.store.clearRecentSearches,
                            child: const Text(
                              'Clear',
                              style: TextStyle(
                                color: AppColors.red,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final item in recent)
                            InputChip(
                              label: Text(item),
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: AppColors.hairline),
                              onPressed: () {
                                _controller.text = item;
                                _runSearch(item);
                              },
                              onDeleted: () =>
                                  widget.store.removeRecentSearch(item),
                            ),
                        ],
                      ),
                    ] else
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'Try searching for "kwacha", "parliament", "Flames", or "Lilongwe".',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                  ] else if (_searching)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: CircularProgressIndicator(color: AppColors.red),
                      ),
                    )
                  else if (_error != null)
                    Text(
                      _error!,
                      style: const TextStyle(color: AppColors.red),
                    )
                  else if (_results.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppColors.paper,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.hairline),
                      ),
                      child: Text(
                        'No stories matched "$_activeQuery".',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 14,
                        ),
                      ),
                    )
                  else ...[
                    for (int i = 0; i < _results.length; i++) ...[
                      NewsListTile(
                        article: _results[i],
                        compact: !widget.isDesktop,
                        isBookmarked:
                            widget.store.isBookmarked(_results[i].articleId),
                        onTap: () => widget.onOpenArticle(_results[i]),
                        onToggleBookmark: () =>
                            widget.store.toggleBookmark(_results[i]),
                      ),
                      if (i < _results.length - 1)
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
        );
      },
    );
  }
}
