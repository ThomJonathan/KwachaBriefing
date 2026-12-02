import 'package:flutter/material.dart';
import 'package:newapp/models/article.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:newapp/widgets/article_image.dart';
import 'package:newapp/widgets/source_badge.dart';

/// Featured hero card for the "Top story" slot on desktop and mobile.
class TopStoryCard extends StatelessWidget {
  const TopStoryCard({
    super.key,
    required this.article,
    required this.onTap,
    this.aspectRatio = 1.24,
  });

  final Article article;
  final VoidCallback onTap;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: aspectRatio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ArticleImage(
                  imageUrl: article.imageUrl,
                  sourceSlug: article.sourceSlug,
                  sourceName: article.sourceName,
                  isHero: true,
                ),
                // Bottom readability scrim over the photograph.
                const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.32, 0.62, 1.0],
                        colors: [
                          Color(0x00000000),
                          Color(0x8A100D0B),
                          Color(0xE60D0A08),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: isWide ? 24 : 18,
                  right: isWide ? 24 : 18,
                  bottom: isWide ? 22 : 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.red,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          article.categoryLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            height: 1.1,
                          ),
                        ),
                      ),
                      SizedBox(height: isWide ? 12 : 10),
                      Text(
                        article.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.serif(
                          isWide ? 27 : 22,
                          weight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.16,
                        ),
                      ),
                      SizedBox(height: isWide ? 14 : 11),
                      Row(
                        children: [
                          SourceBadge(
                            sourceSlug: article.sourceSlug,
                            sourceName: article.sourceName,
                            size: 22,
                            borderedOnDark: true,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${article.sourceName}  •  ${article.relativeTime()}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xEBFFFFFF),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
