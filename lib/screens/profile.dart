import 'package:flutter/material.dart';
import 'package:newapp/services/local_news_store.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:newapp/widgets/source_badge.dart';

/// Local preferences tab for followed publishers and cached storage management.
class ProfileTab extends StatelessWidget {
  const ProfileTab({
    super.key,
    required this.store,
    required this.isDesktop,
  });

  final LocalNewsStore store;
  final bool isDesktop;

  static const List<({String slug, String name, String kind})> _publishers = [
    (slug: 'zodiak', name: 'Zodiak', kind: 'Broadcaster'),
    (slug: 'nation', name: 'The Nation', kind: 'Newspaper'),
    (slug: 'times-360', name: 'Times 360', kind: 'Newspaper'),
    (slug: 'nyasa-times', name: 'Nyasa Times', kind: 'Online news'),
    (slug: 'malawi-voice', name: 'Malawi Voice', kind: 'Online news'),
    (slug: 'malawi24', name: 'Malawi24', kind: 'Online news'),
  ];

  @override
  Widget build(BuildContext context) {
    final horizontalPadding = isDesktop ? 32.0 : 16.0;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: 24,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Profile & Sources',
                    style: AppText.serif(28, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Follow preferred Malawian newsrooms and manage local cache.',
                    style: TextStyle(fontSize: 13.5, color: AppColors.muted),
                  ),
                  const SizedBox(height: 22),
                  const Text('TRUSTED NEWSROOMS', style: AppText.label),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.hairline),
                    ),
                    child: Column(
                      children: [
                        for (int i = 0; i < _publishers.length; i++) ...[
                          SwitchListTile(
                            value: store.isFollowing(_publishers[i].slug),
                            activeThumbColor: AppColors.red,
                            onChanged: (_) => store
                                .toggleFollowedSource(_publishers[i].slug),
                            secondary: SourceBadge(
                              sourceSlug: _publishers[i].slug,
                              sourceName: _publishers[i].name,
                              size: 32,
                            ),
                            title: Text(
                              _publishers[i].name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14.5,
                              ),
                            ),
                            subtitle: Text(
                              _publishers[i].kind,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                          if (i < _publishers.length - 1)
                            const Divider(height: 1, color: AppColors.hairline),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text('DATA & CACHE', style: AppText.label),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.hairline),
                    ),
                    child: Column(
                      children: [
                        ListTile(
                          title: const Text('Cached home stories'),
                          subtitle: Text(
                            '${store.cachedHome.length} stories cached for instant startup',
                          ),
                          trailing: TextButton(
                            onPressed: store.cachedHome.isEmpty
                                ? null
                                : store.clearHomeCache,
                            child: const Text('Clear'),
                          ),
                        ),
                        const Divider(height: 1, color: AppColors.hairline),
                        ListTile(
                          title: const Text('Recent search history'),
                          subtitle: Text(
                            '${store.recentSearches.length} saved queries',
                          ),
                          trailing: TextButton(
                            onPressed: store.recentSearches.isEmpty
                                ? null
                                : store.clearRecentSearches,
                            child: const Text('Clear'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
