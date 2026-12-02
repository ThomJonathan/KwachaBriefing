import 'package:flutter/material.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:newapp/widgets/article_image_native.dart'
    if (dart.library.js_interop) 'package:newapp/widgets/article_image_web.dart'
    as platform;
import 'package:newapp/widgets/source_badge.dart';

/// Displays an article photo on mobile, desktop, and web, with a clean
/// print-inspired fallback when the feed has no image or fails to load.
///
/// Tracks failed URLs in memory so broken URLs render the lightweight fallback
/// immediately instead of retrying repeatedly during scrolling.
class ArticleImage extends StatelessWidget {
  const ArticleImage({
    super.key,
    required this.imageUrl,
    required this.sourceSlug,
    required this.sourceName,
    this.isHero = false,
  });

  final String? imageUrl;
  final String sourceSlug;
  final String sourceName;
  final bool isHero;

  static final Set<String> _failedUrls = <String>{};

  static void markFailed(String url) {
    if (_failedUrls.length > 500) {
      _failedUrls.clear();
    }
    _failedUrls.add(url);
  }

  @override
  Widget build(BuildContext context) {
    final fallback = _EditorialFallback(
      sourceSlug: sourceSlug,
      sourceName: sourceName,
      isHero: isHero,
    );

    final url = imageUrl;
    if (url == null || url.isEmpty || _failedUrls.contains(url)) {
      return fallback;
    }

    return platform.buildPlatformImage(
      imageUrl: url,
      memCacheWidth: isHero ? 1200 : 260,
      memCacheHeight: isHero ? null : 195,
      placeholder: const ColoredBox(color: AppColors.hairline),
      fallback: fallback,
      onError: () => markFailed(url),
    );
  }
}

class _EditorialFallback extends StatelessWidget {
  const _EditorialFallback({
    required this.sourceSlug,
    required this.sourceName,
    required this.isHero,
  });

  final String sourceSlug;
  final String sourceName;
  final bool isHero;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: isHero ? const Color(0xFF231E1A) : AppColors.paper,
        border: isHero ? null : Border.all(color: AppColors.hairline),
      ),
      alignment: Alignment.center,
      child: isHero
          ? Opacity(
              opacity: 0.25,
              child: SourceBadge(
                sourceSlug: sourceSlug,
                sourceName: sourceName,
                size: 56,
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SourceBadge(
                  sourceSlug: sourceSlug,
                  sourceName: sourceName,
                  size: 26,
                ),
                const SizedBox(height: 5),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    sourceName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
