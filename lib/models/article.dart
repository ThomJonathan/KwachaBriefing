/// Alias matching the architecture naming (`NewsArticle` / `Article`).
typedef NewsArticle = Article;

/// News article returned by `GET /articles` from the Neon backend.
class Article {
  const Article({
    required this.articleId,
    required this.sourceId,
    required this.sourceSlug,
    required this.sourceName,
    required this.sourceType,
    required this.category,
    required this.title,
    required this.summary,
    required this.imageUrl,
    required this.url,
    required this.author,
    required this.publishedAt,
    required this.publishedAtEstimated,
  });

  factory Article.fromJson(Map<String, dynamic> json) {
    final rawId = json['article_id'];
    final rawSourceId = json['source_id'];
    final rawPub = json['published_at'] as String?;

    return Article(
      articleId: rawId is int ? rawId : int.tryParse('$rawId') ?? 0,
      sourceId: rawSourceId is int
          ? rawSourceId
          : int.tryParse('$rawSourceId') ?? 0,
      sourceSlug: (json['source_slug'] as String? ?? '').trim(),
      sourceName: (json['source_name'] as String? ?? 'Unknown').trim(),
      sourceType: (json['source_type'] as String? ?? 'online').trim(),
      category: (json['category'] as String? ?? 'national').trim(),
      title: decodeHtmlEntities((json['title'] as String? ?? '').trim()),
      summary: _cleanNullable(json['summary'] as String?),
      imageUrl: _cleanHttpUrl(json['image_url'] as String?),
      url: (json['url'] as String? ?? '').trim(),
      author: _cleanNullable(json['author'] as String?),
      publishedAt: rawPub != null
          ? DateTime.tryParse(rawPub)?.toLocal() ?? DateTime.now()
          : DateTime.now(),
      publishedAtEstimated: json['published_at_estimated'] == true,
    );
  }

  final int articleId;
  final int sourceId;
  final String sourceSlug;
  final String sourceName;
  final String sourceType;
  final String category;
  final String title;
  final String? summary;
  final String? imageUrl;
  final String url;
  final String? author;
  final DateTime publishedAt;
  final bool publishedAtEstimated;

  Map<String, dynamic> toJson() => {
        'article_id': articleId,
        'source_id': sourceId,
        'source_slug': sourceSlug,
        'source_name': sourceName,
        'source_type': sourceType,
        'category': category,
        'title': title,
        'summary': summary,
        'image_url': imageUrl,
        'url': url,
        'author': author,
        'published_at': publishedAt.toUtc().toIso8601String(),
        'published_at_estimated': publishedAtEstimated,
      };

  String get categoryLabel {
    if (category.isEmpty) return 'NATIONAL';
    return category.toUpperCase();
  }

  bool get hasImage => imageUrl != null && imageUrl!.isNotEmpty;

  String relativeTime([DateTime? reference]) {
    final now = reference ?? DateTime.now();
    final diff = now.difference(publishedAt);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours == 1) return '1 hr ago';
    if (diff.inHours < 24) return '${diff.inHours} hrs ago';
    if (diff.inDays == 1) return '1 day ago';
    return '${diff.inDays} days ago';
  }

  static String decodeHtmlEntities(String input) {
    if (input.isEmpty) return input;

    var text = input;

    const namedEntities = <String, String>{
      '&ldquo;': '“',
      '&rdquo;': '”',
      '&lsquo;': '‘',
      '&rsquo;': '’',
      '&quot;': '"',
      '&apos;': "'",
      '&amp;': '&',
      '&nbsp;': ' ',
      '&ndash;': '–',
      '&mdash;': '—',
      '&lt;': '<',
      '&gt;': '>',
      '&hellip;': '…',
      '&copy;': '©',
      '&reg;': '®',
      '&trade;': '™',
      '&bull;': '•',
    };

    namedEntities.forEach((entity, replacement) {
      text = text.replaceAll(entity, replacement);
    });

    // Decimal entities like &#8220;
    text = text.replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
      final code = int.tryParse(match.group(1)!);
      if (code != null) {
        return String.fromCharCode(code);
      }
      return match.group(0)!;
    });

    // Hex entities like &#x201C;
    text = text.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (match) {
      final code = int.tryParse(match.group(1)!, radix: 16);
      if (code != null) {
        return String.fromCharCode(code);
      }
      return match.group(0)!;
    });

    return text;
  }

  static String? _cleanNullable(String? value) {
    if (value == null) return null;
    final decoded = decodeHtmlEntities(value).trim();
    return decoded.isEmpty ? null : decoded;
  }

  static String? _cleanHttpUrl(String? value) {
    final cleaned = _cleanNullable(value);
    if (cleaned == null) return null;
    final uri = Uri.tryParse(cleaned);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    return cleaned;
  }
}
