import 'package:flutter/material.dart';
import 'package:newapp/models/article.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:newapp/widgets/article_image.dart';
import 'package:newapp/widgets/source_badge.dart';

/// Editorial row used in the "Latest news" feed on both desktop and mobile.
class NewsListTile extends StatelessWidget {
  const NewsListTile({
    super.key,
    required this.article,
    required this.isBookmarked,
    required this.onTap,
    required this.onToggleBookmark,
    this.compact = false,
  });

  final Article article;
  final bool isBookmarked;
  final VoidCallback onTap;
  final VoidCallback onToggleBookmark;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final thumbWidth = compact ? 96.0 : 104.0;
    final thumbHeight = compact ? 72.0 : 78.0;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 13 : 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    article.categoryLabel,
                    style: const TextStyle(
                      color: AppColors.red,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    article.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.serif(
                      compact ? 15.5 : 16.5,
                      weight: FontWeight.w700,
                      color: AppColors.ink,
                      height: 1.24,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      SourceBadge(
                        sourceSlug: article.sourceSlug,
                        sourceName: article.sourceName,
                        size: 18,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          '${article.sourceName}  •  ${article.relativeTime()}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      InkResponse(
                        onTap: onToggleBookmark,
                        radius: 18,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            isBookmarked
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded,
                            size: 18,
                            color: isBookmarked
                                ? AppColors.red
                                : AppColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: thumbWidth,
                height: thumbHeight,
                child: ArticleImage(
                  imageUrl: article.imageUrl,
                  sourceSlug: article.sourceSlug,
                  sourceName: article.sourceName,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
