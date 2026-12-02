import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:newapp/models/article.dart';
import 'package:newapp/services/local_news_store.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:newapp/widgets/article_image.dart';
import 'package:newapp/widgets/source_badge.dart';
import 'package:url_launcher/url_launcher.dart';

enum TokenType { url, amount, number, text }

class TextToken {
  const TextToken({
    required this.type,
    required this.text,
    this.url,
  });

  final TokenType type;
  final String text;
  final String? url;
}

/// Tokenizer that detects URLs, financial amounts/currencies, and figures/percentages.
class ArticleTextFormatter {
  const ArticleTextFormatter._();

  static final RegExp _urlRegex = RegExp(
    r'(https?://[^\s<>()]+|www\.[^\s<>()]+)',
    caseSensitive: false,
  );

  static List<TextToken> tokenize(String input) {
    final tokens = <TextToken>[];

    final urlMatches = _urlRegex.allMatches(input).toList();
    if (urlMatches.isEmpty) {
      _tokenizeSubtext(input, tokens);
      return tokens;
    }

    int lastIndex = 0;
    for (final match in urlMatches) {
      if (match.start > lastIndex) {
        _tokenizeSubtext(input.substring(lastIndex, match.start), tokens);
      }
      final rawUrl = match.group(0)!;
      var fullUrl = rawUrl;
      if (rawUrl.toLowerCase().startsWith('www.')) {
        fullUrl = 'https://$rawUrl';
      }
      tokens.add(
        TextToken(
          type: TokenType.url,
          text: rawUrl,
          url: fullUrl,
        ),
      );
      lastIndex = match.end;
    }

    if (lastIndex < input.length) {
      _tokenizeSubtext(input.substring(lastIndex), tokens);
    }

    return tokens;
  }

  static void _tokenizeSubtext(String text, List<TextToken> tokens) {
    final combinedRegex = RegExp(
      r'((?:\$|MWK|MK|K|£|€)\s*\d+[\d.,]*(?:\s*(?:billion|million|thousand|trillion|m|b|k))?)|(\b\d+(?:\.\d+)?%|\b\d{1,3}(?:,\d{3})+(?:\.\d+)?\b|\b\d+\b)',
      caseSensitive: false,
    );

    final matches = combinedRegex.allMatches(text).toList();
    if (matches.isEmpty) {
      tokens.add(TextToken(type: TokenType.text, text: text));
      return;
    }

    int lastIndex = 0;
    for (final match in matches) {
      if (match.start > lastIndex) {
        tokens.add(
          TextToken(
            type: TokenType.text,
            text: text.substring(lastIndex, match.start),
          ),
        );
      }

      final isAmount = match.group(1) != null;
      tokens.add(
        TextToken(
          type: isAmount ? TokenType.amount : TokenType.number,
          text: match.group(0)!,
        ),
      );

      lastIndex = match.end;
    }

    if (lastIndex < text.length) {
      tokens.add(
        TextToken(
          type: TokenType.text,
          text: text.substring(lastIndex),
        ),
      );
    }
  }

  static int countFigures(String text) {
    final tokens = tokenize(text);
    return tokens
        .where((t) => t.type == TokenType.amount || t.type == TokenType.number)
        .length;
  }

  static int readingTimeMinutes(String text) {
    final words = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    return (words / 180).ceil().clamp(1, 60);
  }
}

/// Full-page editorial reading view for a single [Article].
class ArticleDetailScreen extends StatefulWidget {
  const ArticleDetailScreen({
    super.key,
    required this.article,
    required this.store,
  });

  final Article article;
  final LocalNewsStore store;

  @override
  State<ArticleDetailScreen> createState() => _ArticleDetailScreenState();
}

class _ArticleDetailScreenState extends State<ArticleDetailScreen> {
  double _fontSize = 17.0;

  Future<void> _openPublisherPage([String? overrideUrl]) async {
    final target = overrideUrl ?? widget.article.url;
    final uri = Uri.tryParse(target);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.platformDefault);
  }

  List<String> _paragraphs(String text) {
    final decoded = Article.decodeHtmlEntities(text).trim();
    if (decoded.isEmpty) return const [];

    const abbrevs = {
      'mr', 'mrs', 'ms', 'dr', 'prof', 'sr', 'jr', 'st', 'vs',
      'am', 'pm', 'jan', 'feb', 'mar', 'apr', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
      'mwk', 'mk', 'k', 'vol', 'no', 'inc', 'ltd', 'co', 'u.s', 'e.g', 'i.e', 'etc'
    };

    final rawBlocks = decoded
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((b) => b.trim())
        .where((b) => b.isNotEmpty)
        .toList();

    final resultParagraphs = <String>[];

    for (final block in rawBlocks) {
      if (!block.contains('.')) {
        resultParagraphs.add(block);
        continue;
      }

      final buffer = StringBuffer();
      final words = block.split(RegExp(r'\s+'));

      for (int i = 0; i < words.length; i++) {
        final word = words[i];
        buffer.write(word);

        final isLastWord = i == words.length - 1;
        if (!isLastWord) {
          buffer.write(' ');
        }

        final cleanWord = word.replaceAll(RegExp(r'[”"’\)\)]+$'), '');
        if (cleanWord.endsWith('.')) {
          final base = cleanWord.substring(0, cleanWord.length - 1).toLowerCase();
          final isAbbrev = abbrevs.contains(base) || (base.length == 1 && RegExp(r'[a-z]').hasMatch(base));
          final isNumber = RegExp(r'^\d+\.$').hasMatch(cleanWord);

          if (!isAbbrev && !isNumber) {
            final p = buffer.toString().trim();
            if (p.isNotEmpty) {
              resultParagraphs.add(p);
              buffer.clear();
            }
          }
        }
      }

      final remaining = buffer.toString().trim();
      if (remaining.isNotEmpty) {
        resultParagraphs.add(remaining);
      }
    }

    return resultParagraphs.isEmpty ? [decoded] : resultParagraphs;
  }

  Widget _buildParagraphWidget({
    required String paragraph,
    required bool isLead,
  }) {
    final tokens = ArticleTextFormatter.tokenize(paragraph);
    final spans = <InlineSpan>[];

    final baseStyle = TextStyle(
      fontSize: isLead ? _fontSize * 1.1 : _fontSize,
      height: 1.68,
      color: isLead ? AppColors.ink : AppColors.inkSoft,
      fontWeight: isLead ? FontWeight.w500 : FontWeight.w400,
      letterSpacing: 0.15,
    );

    for (final token in tokens) {
      switch (token.type) {
        case TokenType.url:
          final recognizer = TapGestureRecognizer()
            ..onTap = () {
              if (token.url != null) _openPublisherPage(token.url);
            };
          spans.add(
            TextSpan(
              text: token.text,
              style: baseStyle.copyWith(
                color: AppColors.red,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.red.withValues(alpha: 0.6),
              ),
              recognizer: recognizer,
            ),
          );
          break;

        case TokenType.amount:
          spans.add(
            TextSpan(
              text: token.text,
              style: baseStyle.copyWith(
                fontWeight: FontWeight.w700,
                color: const Color(0xFFC5221F),
                backgroundColor: const Color(0xFFFFF1F2),
              ),
            ),
          );
          break;

        case TokenType.number:
          spans.add(
            TextSpan(
              text: token.text,
              style: baseStyle.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
                backgroundColor: const Color(0xFFF1F5F9),
              ),
            ),
          );
          break;

        case TokenType.text:
          spans.add(
            TextSpan(
              text: token.text,
              style: baseStyle,
            ),
          );
          break;
      }
    }

    return Padding(
      padding: EdgeInsets.only(bottom: isLead ? 22 : 18),
      child: SelectableText.rich(
        TextSpan(children: spans),
        style: baseStyle,
      ),
    );
  }

  Widget _buildReaderToolbar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.format_size_rounded,
            size: 18,
            color: AppColors.muted,
          ),
          const SizedBox(width: 8),
          const Text(
            'Text size',
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Spacer(),
          _buildFontSizeButton(label: 'A-', size: 15.0),
          const SizedBox(width: 6),
          _buildFontSizeButton(label: 'A', size: 17.0),
          const SizedBox(width: 6),
          _buildFontSizeButton(label: 'A+', size: 19.5),
        ],
      ),
    );
  }

  Widget _buildFontSizeButton({required String label, required double size}) {
    final active = _fontSize == size;
    return InkWell(
      onTap: () => setState(() => _fontSize = size),
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? AppColors.ink : Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? AppColors.ink : AppColors.hairline,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : AppColors.inkSoft,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final article = widget.article;
    final formattedDate =
        DateFormat('EEEE, d MMMM y • HH:mm').format(article.publishedAt);
    final summaryText = article.summary ?? '';
    final readTime = ArticleTextFormatter.readingTimeMinutes(summaryText);
    final figuresCount = ArticleTextFormatter.countFigures(summaryText);

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final bookmarked = widget.store.isBookmarked(article.articleId);
        final paragraphs = _paragraphs(summaryText);

        return Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back_rounded, color: AppColors.ink),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SourceBadge(
                  sourceSlug: article.sourceSlug,
                  sourceName: article.sourceName,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    article.sourceName,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: bookmarked ? 'Remove bookmark' : 'Save bookmark',
                icon: Icon(
                  bookmarked
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: bookmarked ? AppColors.red : AppColors.muted,
                ),
                onPressed: () => widget.store.toggleBookmark(article),
              ),
              IconButton(
                tooltip: 'Open original page',
                icon: const Icon(
                  Icons.open_in_new_rounded,
                  size: 20,
                  color: AppColors.inkSoft,
                ),
                onPressed: () => _openPublisherPage(),
              ),
              const SizedBox(width: 4),
            ],
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, thickness: 1, color: AppColors.hairline),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 740),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.redSoft,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            article.categoryLabel,
                            style: const TextStyle(
                              color: AppColors.red,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.paper,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: AppColors.hairline),
                          ),
                          child: Text(
                            '$readTime min read',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      article.title,
                      style: AppText.serif(
                        30,
                        weight: FontWeight.w700,
                        color: AppColors.ink,
                        height: 1.18,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      [
                        if (article.author != null) 'By ${article.author!}',
                        formattedDate,
                      ].join('  •  '),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _buildReaderToolbar(),
                    if (article.hasImage) ...[
                      const SizedBox(height: 20),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: ArticleImage(
                            imageUrl: article.imageUrl,
                            sourceSlug: article.sourceSlug,
                            sourceName: article.sourceName,
                            isHero: true,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    if (figuresCount > 0) ...[
                      Row(
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 15,
                            color: AppColors.red,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$figuresCount key figure${figuresCount > 1 ? "s" : ""} & link${figuresCount > 1 ? "s" : ""} highlighted',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (paragraphs.isNotEmpty)
                      for (int p = 0; p < paragraphs.length; p++)
                        _buildParagraphWidget(
                          paragraph: paragraphs[p],
                          isLead: p == 0,
                        )
                    else
                      const Text(
                        'Read the full story directly on the publisher\'s website below.',
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.6,
                          color: AppColors.muted,
                        ),
                      ),
                    const SizedBox(height: 20),
                    const Divider(height: 1, color: AppColors.hairline),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => _openPublisherPage(),
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: Text(
                          'Read full article on ${article.sourceName}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
