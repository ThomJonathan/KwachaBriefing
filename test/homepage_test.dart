import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:newapp/models/article.dart';
import 'package:newapp/screens/homepage.dart';
import 'package:newapp/screens/readNews.dart';
import 'package:newapp/services/local_news_store.dart';
import 'package:newapp/services/news_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

NewsApiService _mockApi(
  List<Map<String, dynamic>> rows, {
  void Function(Uri)? onRequest,
}) {
  final client = MockClient((request) async {
    onRequest?.call(request.url);
    if (request.url.host == 'api.open-meteo.com') {
      return http.Response(
        jsonEncode({
          'current': {'temperature_2m': 24.2}
        }),
        200,
      );
    }

    var filtered = List<Map<String, dynamic>>.from(rows);

    final cat = request.url.queryParameters['category'];
    if (cat != null && cat.isNotEmpty) {
      filtered = filtered.where((r) => r['category'] == cat).toList();
    }

    final q = request.url.queryParameters['q']?.toLowerCase();
    if (q != null && q.isNotEmpty) {
      filtered = filtered
          .where((r) =>
              (r['title'] as String).toLowerCase().contains(q) ||
              ((r['summary'] as String?) ?? '').toLowerCase().contains(q))
          .toList();
    }

    final beforeIdRaw = request.url.queryParameters['before_id'];
    if (beforeIdRaw != null) {
      final beforeId = int.parse(beforeIdRaw);
      final idx = filtered.indexWhere((r) => int.parse('${r['article_id']}') == beforeId);
      if (idx >= 0) {
        filtered = filtered.sublist(idx + 1);
      }
    }

    final limitRaw = request.url.queryParameters['limit'];
    if (limitRaw != null) {
      final limit = int.parse(limitRaw);
      if (filtered.length > limit) {
        filtered = filtered.sublist(0, limit);
      }
    }

    return http.Response(jsonEncode(filtered), 200);
  });
  return NewsApiService(client: client, baseUrl: 'https://example.test');
}

List<Map<String, dynamic>> _generateRows(int count) {
  final now = DateTime.now().toUtc();
  return List.generate(count, (i) {
    final id = 1000 - i;
    return {
      'article_id': '$id',
      'source_id': i.isEven ? 2 : 3,
      'source_slug': i.isEven ? 'nation' : 'times-360',
      'source_name': i.isEven ? 'The Nation' : 'Times 360',
      'source_type': 'newspaper',
      'category': i % 3 == 0 ? 'business' : 'national',
      'title': i == 0
          ? 'New bridge opens, easing travel across Lilongwe'
          : 'Briefing headline #$id on Malawi economy',
      'summary':
          'First paragraph of story $id.\n\nSecond paragraph with deeper detail.',
      'image_url': i == 0
          ? 'https://mwnation.com/wp-content/uploads/2026/12/test.jpg'
          : null,
      'url': 'https://mwnation.com/story-$id',
      'author': 'Staff Reporter',
      'published_at': now.subtract(Duration(minutes: 10 + i * 5)).toIso8601String(),
      'published_at_estimated': false,
    };
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Article.fromJson & toJson round-trip Neon string article_id', () {
    final raw = _generateRows(1).first;
    final article = Article.fromJson(raw);
    expect(article.articleId, 1000);
    expect(article.sourceName, 'The Nation');
    final roundTrip = Article.fromJson(article.toJson());
    expect(roundTrip.articleId, 1000);
    expect(roundTrip.title, article.title);
  });

  testWidgets('desktop uses top nav, mobile uses bottom nav, zero overflows',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final api = _mockApi(_generateRows(5));
    await tester.pumpWidget(MaterialApp(home: HomePage(apiService: api)));
    await tester.pumpAndSettle();

    expect(find.text('KWACHA'), findsOneWidget);
    expect(find.text('Top story'), findsOneWidget);
    expect(find.text('Featured stories'), findsOneWidget);
    expect(find.text('Latest news'), findsOneWidget);
    expect(find.text('Lilongwe'), findsOneWidget);
    expect(find.text('24°'), findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(tester.takeException(), isNull);

    // Switch to mobile viewport.
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('Top story'), findsOneWidget);
    expect(find.text('Bookmarks'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'initial batch fetches 20 (+1) and scroll near bottom triggers cursor batch of 15 (+1)',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final requests = <Uri>[];
    final api = _mockApi(
      _generateRows(30),
      onRequest: (uri) {
        if (uri.path == '/articles') requests.add(uri);
      },
    );

    await tester.pumpWidget(MaterialApp(home: HomePage(apiService: api)));
    await tester.pumpAndSettle();

    expect(requests.length, 1);
    expect(requests.first.queryParameters['limit'], '21');

    // Scroll close to bottom to trigger automatic cursor pagination.
    final scrollable = find.byType(Scrollable).first;
    await tester.drag(scrollable, const Offset(0, -4000));
    await tester.pumpAndSettle();

    expect(requests.length, greaterThanOrEqualTo(2));
    expect(requests[1].queryParameters['limit'], '16');
    expect(requests[1].queryParameters['before_id'], isNotNull);
    expect(requests[1].queryParameters['before_published'], isNotNull);
    expect(find.text('Briefing headline #975 on Malawi economy'), findsOneWidget);
  });

  testWidgets('cached stories render immediately and search debounces 350ms',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final rows = _generateRows(5);
    final store = LocalNewsStore();
    await store.init();
    await store.saveHomeCache([Article.fromJson(rows.first)]);

    final searchRequests = <String>[];
    final api = _mockApi(
      rows,
      onRequest: (uri) {
        final q = uri.queryParameters['q'];
        if (q != null) searchRequests.add(q);
      },
    );

    await tester.pumpWidget(
      MaterialApp(home: HomePage(apiService: api, store: store)),
    );
    await tester.pump();

    // Cached story renders immediately before async refresh settles.
    expect(
      find.text('New bridge opens, easing travel across Lilongwe'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();

    // Tapping Top story opens dedicated ArticleDetailScreen with paragraphs.
    await tester.tap(
      find.text('New bridge opens, easing travel across Lilongwe'),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ArticleDetailScreen), findsOneWidget);
    expect(find.textContaining('Second paragraph with deeper detail.'),
        findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    // Search tab debounces for 350ms before firing network query.
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Lilongwe');
    await tester.pump(const Duration(milliseconds: 200));
    expect(searchRequests, isEmpty);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(searchRequests, ['Lilongwe']);
    expect(
      find.text('New bridge opens, easing travel across Lilongwe'),
      findsOneWidget,
    );
  });
}
