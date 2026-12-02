import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:newapp/models/article.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local persistence for cached home stories, bookmarks, recent searches, and
/// followed publishers (until cloud sync is added).
class LocalNewsStore extends ChangeNotifier {
  LocalNewsStore({SharedPreferences? prefs}) : _prefs = prefs;

  static const String _kHomeCacheKey = 'kb_home_cache_v1';
  static const String _kBookmarksKey = 'kb_bookmarks_v1';
  static const String _kRecentSearchesKey = 'kb_recent_searches_v1';
  static const String _kFollowedSourcesKey = 'kb_followed_sources_v1';

  static const int _maxCachedHome = 20;
  static const int _maxRecentSearches = 10;

  SharedPreferences? _prefs;
  bool _initialized = false;

  List<Article> _cachedHome = <Article>[];
  List<Article> _bookmarks = <Article>[];
  List<String> _recentSearches = <String>[];
  Set<String> _followedSources = <String>{};

  bool get initialized => _initialized;
  List<Article> get cachedHome => List<Article>.unmodifiable(_cachedHome);
  List<Article> get bookmarks => List<Article>.unmodifiable(_bookmarks);
  List<String> get recentSearches => List<String>.unmodifiable(_recentSearches);
  Set<String> get followedSources => Set<String>.unmodifiable(_followedSources);

  bool isBookmarked(int articleId) =>
      _bookmarks.any((a) => a.articleId == articleId);

  bool isFollowing(String sourceSlug) => _followedSources.contains(sourceSlug);

  Future<void> init() async {
    if (_initialized) return;
    try {
      _prefs ??= await SharedPreferences.getInstance();
    } catch (_) {
      // Tests without platform channels fall back to in-memory state cleanly.
      _initialized = true;
      return;
    }

    final prefs = _prefs!;
    _cachedHome = _decodeArticles(prefs.getString(_kHomeCacheKey));
    _bookmarks = _decodeArticles(prefs.getString(_kBookmarksKey));
    _recentSearches =
        List<String>.from(prefs.getStringList(_kRecentSearchesKey) ?? const []);
    _followedSources = Set<String>.from(
      prefs.getStringList(_kFollowedSourcesKey) ?? const [],
    );

    _initialized = true;
    notifyListeners();
  }

  Future<void> saveHomeCache(List<Article> articles) async {
    _cachedHome = articles.take(_maxCachedHome).toList();
    notifyListeners();
    await _prefs?.setString(
      _kHomeCacheKey,
      jsonEncode(_cachedHome.map((a) => a.toJson()).toList()),
    );
  }

  Future<void> clearHomeCache() async {
    _cachedHome = <Article>[];
    notifyListeners();
    await _prefs?.remove(_kHomeCacheKey);
  }

  Future<void> toggleBookmark(Article article) async {
    final existingIdx =
        _bookmarks.indexWhere((a) => a.articleId == article.articleId);
    if (existingIdx >= 0) {
      _bookmarks = [
        ..._bookmarks.sublist(0, existingIdx),
        ..._bookmarks.sublist(existingIdx + 1),
      ];
    } else {
      _bookmarks = [article, ..._bookmarks];
    }
    notifyListeners();
    await _prefs?.setString(
      _kBookmarksKey,
      jsonEncode(_bookmarks.map((a) => a.toJson()).toList()),
    );
  }

  Future<void> addRecentSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    _recentSearches = [
      clean,
      ..._recentSearches.where(
        (q) => q.toLowerCase() != clean.toLowerCase(),
      ),
    ].take(_maxRecentSearches).toList();
    notifyListeners();
    await _prefs?.setStringList(_kRecentSearchesKey, _recentSearches);
  }

  Future<void> removeRecentSearch(String query) async {
    _recentSearches = _recentSearches.where((q) => q != query).toList();
    notifyListeners();
    await _prefs?.setStringList(_kRecentSearchesKey, _recentSearches);
  }

  Future<void> clearRecentSearches() async {
    _recentSearches = <String>[];
    notifyListeners();
    await _prefs?.remove(_kRecentSearchesKey);
  }

  Future<void> toggleFollowedSource(String sourceSlug) async {
    if (_followedSources.contains(sourceSlug)) {
      _followedSources = Set<String>.from(_followedSources)..remove(sourceSlug);
    } else {
      _followedSources = Set<String>.from(_followedSources)..add(sourceSlug);
    }
    notifyListeners();
    await _prefs?.setStringList(
      _kFollowedSourcesKey,
      _followedSources.toList(),
    );
  }

  static List<Article> _decodeArticles(String? raw) {
    if (raw == null || raw.isEmpty) return <Article>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Article>[];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(Article.fromJson)
          .toList();
    } catch (_) {
      return <Article>[];
    }
  }
}
