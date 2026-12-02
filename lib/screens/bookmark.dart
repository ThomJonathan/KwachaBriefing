import 'package:flutter/material.dart';
import 'package:newapp/models/article.dart';
import 'package:newapp/services/local_news_store.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:newapp/widgets/news_list_tile.dart';

/// Locally persisted reading list tab.
class BookmarksTab extends StatelessWidget {
  const BookmarksTab({
    super.key,
    required this.store,
    required this.onOpenArticle,
    required this.isDesktop,
  });

  final LocalNewsStore store;
  final void Function(Article) onOpenArticle;
  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final horizontalPadding = isDesktop ? 32.0 : 16.0;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final saved = store.bookmarks;
        return SingleChildScrollView(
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
                    'Bookmarks',
                    style: AppText.serif(28, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    saved.isEmpty
                        ? 'Stories you save appear here offline.'
                        : '${saved.length} saved ${saved.length == 1 ? 'story' : 'stories'}',
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (saved.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(28),
                      decoration: BoxDecoration(
                        color: AppColors.paper,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.hairline),
                      ),
                      child: const Text(
                        'Tap the bookmark icon on any story in Home, Categories, or Search to save it for later.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.muted, fontSize: 14),
                      ),
                    )
                  else
                    for (int i = 0; i < saved.length; i++) ...[
                      NewsListTile(
                        article: saved[i],
                        compact: !isDesktop,
                        isBookmarked: true,
                        onTap: () => onOpenArticle(saved[i]),
                        onToggleBookmark: () => store.toggleBookmark(saved[i]),
                      ),
                      if (i < saved.length - 1)
                        const Divider(height: 1, color: AppColors.hairline),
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
