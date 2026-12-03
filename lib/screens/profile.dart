import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:newapp/services/local_news_store.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:newapp/widgets/source_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Local preferences tab for followed publishers, user authentication via Neon/Supabase Auth, and cached storage management.
class ProfileTab extends StatefulWidget {
  const ProfileTab({
    super.key,
    required this.store,
    required this.isDesktop,
  });

  final LocalNewsStore store;
  final bool isDesktop;

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  late final StreamSubscription<AuthState> _authSubscription;
  User? _currentUser;
  bool _isLoading = false;
  Map<String, dynamic>? _userProfile;

  static const List<({String slug, String name, String kind})> _publishers = [
    (slug: 'zodiak', name: 'Zodiak', kind: 'Broadcaster'),
    (slug: 'nation', name: 'The Nation', kind: 'Newspaper'),
    (slug: 'times-360', name: 'Times 360', kind: 'Newspaper'),
    (slug: 'nyasa-times', name: 'Nyasa Times', kind: 'Online news'),
    (slug: 'malawi-voice', name: 'Malawi Voice', kind: 'Online news'),
    (slug: 'malawi24', name: 'Malawi24', kind: 'Online news'),
  ];

  @override
  void initState() {
    super.initState();
    final client = Supabase.instance.client;
    _currentUser = client.auth.currentUser;
    if (_currentUser != null) {
      _loadOrCreateProfile(_currentUser!);
    }

    _authSubscription = client.auth.onAuthStateChange.listen((data) {
      setState(() {
        _currentUser = data.session?.user;
      });
      if (_currentUser != null) {
        _loadOrCreateProfile(_currentUser!);
      } else {
        setState(() {
          _userProfile = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }

  Future<void> _loadOrCreateProfile(User user) async {
    try {
      final client = Supabase.instance.client;
      // Try fetching profile from user_profiles
      final existing = await client
          .from('user_profiles')
          .select()
          .eq('user_id', user.id)
          .maybeSingle();

      if (existing != null) {
        if (mounted) {
          setState(() {
            _userProfile = existing;
          });
        }
      } else {
        // Upsert default profile from metadata
        final metadata = user.userMetadata;
        final displayName = metadata?['full_name'] ??
            metadata?['name'] ??
            user.email?.split('@').first ??
            'User';
        final avatarUrl = metadata?['avatar_url'] ?? metadata?['picture'];

        final newProfile = {
          'user_id': user.id,
          'display_name': displayName,
          'avatar_url': avatarUrl,
          'updated_at': DateTime.now().toIso8601String(),
        };

        await client.from('user_profiles').upsert(newProfile);
        if (mounted) {
          setState(() {
            _userProfile = newProfile;
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading/creating user profile: $e');
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'io.supabase.newapp://login-callback',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to sign in with Google: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signOut() async {
    setState(() => _isLoading = true);
    try {
      await Supabase.instance.client.auth.signOut();
      if (mounted) {
        setState(() {
          _currentUser = null;
          _userProfile = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Signed out successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to sign out: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final horizontalPadding = widget.isDesktop ? 32.0 : 16.0;

    return ListenableBuilder(
      listenable: widget.store,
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
                    'Manage your Neon Auth profile, preferred newsrooms, and local cache.',
                    style: TextStyle(fontSize: 13.5, color: AppColors.muted),
                  ),
                  const SizedBox(height: 22),

                  // -----------------------------------------------------------
                  // ACCOUNT / USER PROFILE SECTION
                  // -----------------------------------------------------------
                  const Text('ACCOUNT', style: AppText.label),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.hairline),
                    ),
                    padding: const EdgeInsets.all(16),
                    child: _isLoading
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(16.0),
                              child: CircularProgressIndicator(
                                color: AppColors.red,
                              ),
                            ),
                          )
                        : _currentUser == null
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Sign in with Google',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Sign in using Neon Auth (Supabase) to sync your profile, bookmarks, and personalized briefings.',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      onPressed: _signInWithGoogle,
                                      icon: const Icon(Icons.login, size: 18),
                                      label: const Text('Sign in with Google'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.red,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 28,
                                        backgroundColor: AppColors.redSoft,
                                        backgroundImage: (_userProfile?[
                                                        'avatar_url'] ??
                                                    _currentUser?.userMetadata?[
                                                        'avatar_url'] ??
                                                    _currentUser?.userMetadata?[
                                                        'picture']) !=
                                                null
                                            ? CachedNetworkImageProvider(
                                                _userProfile?[
                                                        'avatar_url'] ??
                                                    _currentUser?.userMetadata?[
                                                        'avatar_url'] ??
                                                    _currentUser?.userMetadata?[
                                                        'picture'],
                                              )
                                            : null,
                                        child: (_userProfile?[
                                                        'avatar_url'] ??
                                                    _currentUser?.userMetadata?[
                                                        'avatar_url'] ??
                                                    _currentUser?.userMetadata?[
                                                        'picture']) ==
                                                null
                                            ? Text(
                                                (_userProfile?[
                                                            'display_name'] ??
                                                        _currentUser?.email ??
                                                        'U')[0]
                                                    .toUpperCase(),
                                                style: const TextStyle(
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.red,
                                                ),
                                              )
                                            : null,
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _userProfile?['display_name'] ??
                                                  _currentUser?.userMetadata?[
                                                      'full_name'] ??
                                                  _currentUser?.userMetadata?[
                                                      'name'] ??
                                                  _currentUser?.email
                                                      ?.split('@')
                                                      .first ??
                                                  'Authenticated User',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 16,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              _currentUser?.email ?? '',
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                color: AppColors.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  const Divider(height: 1, color: AppColors.hairline),
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'Account Status: Active',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                      TextButton.icon(
                                        onPressed: _signOut,
                                        icon: const Icon(Icons.logout,
                                            size: 16, color: AppColors.red),
                                        label: const Text(
                                          'Sign Out',
                                          style: TextStyle(
                                              color: AppColors.red),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                  ),
                  const SizedBox(height: 24),

                  // -----------------------------------------------------------
                  // TRUSTED NEWSROOMS
                  // -----------------------------------------------------------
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
                            value: widget.store.isFollowing(_publishers[i].slug),
                            activeThumbColor: AppColors.red,
                            onChanged: (_) => widget.store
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

                  // -----------------------------------------------------------
                  // DATA & CACHE
                  // -----------------------------------------------------------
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
                            '${widget.store.cachedHome.length} stories cached for instant startup',
                          ),
                          trailing: TextButton(
                            onPressed: widget.store.cachedHome.isEmpty
                                ? null
                                : widget.store.clearHomeCache,
                            child: const Text('Clear'),
                          ),
                        ),
                        const Divider(height: 1, color: AppColors.hairline),
                        ListTile(
                          title: const Text('Recent search history'),
                          subtitle: Text(
                            '${widget.store.recentSearches.length} saved queries',
                          ),
                          trailing: TextButton(
                            onPressed: widget.store.recentSearches.isEmpty
                                ? null
                                : widget.store.clearRecentSearches,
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
