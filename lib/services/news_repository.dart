import 'package:newapp/models/article.dart';
import 'package:newapp/services/news_api.dart';

/// Performance & data budget constants for Kwacha Briefing.
class NewsFeedBudget {
  const NewsFeedBudget._();

  static const int initialBatchSize = 20;
  static const int nextPageBatchSize = 15;
  static const Duration searchDebounce = Duration(milliseconds: 350);
  static const double scrollTriggerDistancePx = 300;
  static const int maxMemoryItems = 150;
}

/// Cursor-paginated slice of articles returned by [NewsRepository].
class ArticlePage {
  const ArticlePage({
    required this.items,
    required this.hasMore,
    this.nextBeforePublished,
    this.nextBeforeId,
  });

  final List<Article> items;
  final bool hasMore;
  final DateTime? nextBeforePublished;
  final int? nextBeforeId;
}

/// Coordinates keyset/cursor pagination and bounded list merging.
class NewsRepository {
  NewsRepository({required NewsApiService api}) : _api = api;

  final NewsApiService _api;

  Future<ArticlePage> fetchPage({
    String? category,
    String? query,
    List<int>? sourceIds,
    String? sourceType,
    DateTime? beforePublished,
    int? beforeId,
    int limit = NewsFeedBudget.initialBatchSize,
  }) async {
    final rows = await _api.fetchArticles(
      category: category,
      query: query,
      sourceIds: sourceIds,
      sourceType: sourceType,
      beforePublished: beforePublished,
      beforeId: beforeId,
      limit: limit + 1,
    );

    final hasMore = rows.length > limit;
    final items = hasMore ? rows.take(limit).toList() : rows;
    final last = items.isNotEmpty ? items.last : null;

    return ArticlePage(
      items: items,
      hasMore: hasMore,
      nextBeforePublished: last?.publishedAt,
      nextBeforeId: last?.articleId,
    );
  }

  /// Appends [page.items] to [existing] while deduplicating by [Article.articleId]
  /// and keeping in-memory list length bounded at [maxItems].
  static List<Article> mergeBounded(
    List<Article> existing,
    List<Article> incoming, {
    int maxItems = NewsFeedBudget.maxMemoryItems,
  }) {
    final seen = <int>{for (final a in existing) a.articleId};
    final merged = List<Article>.from(existing);
    for (final article in incoming) {
      if (seen.add(article.articleId)) {
        merged.add(article);
      }
    }
    if (merged.length > maxItems) {
      return merged.sublist(0, maxItems);
    }
    return merged;
  }
}
