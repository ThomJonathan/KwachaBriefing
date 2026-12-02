import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:newapp/models/article.dart';
import 'package:newapp/services/local_news_store.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:newapp/widgets/article_image.dart';
import 'package:newapp/widgets/source_badge.dart';
import 'package:url_launcher/url_launcher.dart';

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
  Future<void> _openPublisherPage() async {
    final uri = Uri.tryParse(widget.article.url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.platformDefault);
  }

  List<String> _paragraphs(String text) {
    final blocks = text
        .split(RegExp(r'\n\s*\n'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    return blocks.isEmpty ? [text] : blocks;
  }

  @override
  Widget build(BuildContext context) {
    final article = widget.article;
    final formattedDate =
        DateFormat('EEEE, d MMMM y • HH:mm').format(article.publishedAt);

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final bookmarked = widget.store.isBookmarked(article.articleId);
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
                onPressed: _openPublisherPage,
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
                    const SizedBox(height: 22),
                    if (article.summary != null)
                      for (final paragraph in _paragraphs(article.summary!))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Text(
                            paragraph,
                            style: const TextStyle(
                              fontSize: 16.5,
                              height: 1.65,
                              color: AppColors.inkSoft,
                            ),
                          ),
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
                        onPressed: _openPublisherPage,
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
