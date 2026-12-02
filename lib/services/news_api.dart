import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:newapp/models/article.dart';

/// Client for the Kwacha Briefing Neon Functions API (`collector.ts`).
class NewsApiService {
  NewsApiService({
    http.Client? client,
    String? baseUrl,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        baseUrl = baseUrl ?? defaultBaseUrl;

  static const String defaultBaseUrl = String.fromEnvironment(
    'NEWS_API_BASE_URL',
    defaultValue:
        'https://br-patient-rain-beqez4hr-hello.compute.c-9.us-east-2.aws.neon.tech',
  );

  final http.Client _client;
  final bool _ownsClient;
  final String baseUrl;

  /// Fetches articles using cursor-based pagination and optional filters.
  Future<List<Article>> fetchArticles({
    String? category,
    String? query,
    List<int>? sourceIds,
    String? sourceType,
    DateTime? beforePublished,
    int? beforeId,
    int limit = 20,
  }) async {
    final params = <String, String>{
      'limit': '$limit',
    };
    if (category != null && category.isNotEmpty && category != 'latest') {
      params['category'] = category;
    }
    if (query != null && query.trim().isNotEmpty) {
      params['q'] = query.trim();
    }
    if (sourceIds != null && sourceIds.isNotEmpty) {
      params['source_ids'] = sourceIds.join(',');
    }
    if (sourceType != null && sourceType.isNotEmpty) {
      params['source_type'] = sourceType;
    }
    if (beforePublished != null && beforeId != null) {
      params['before_published'] = beforePublished.toUtc().toIso8601String();
      params['before_id'] = '$beforeId';
    }

    final uri = Uri.parse('$baseUrl/articles').replace(queryParameters: params);
    final response = await _client
        .get(uri, headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 15));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw NewsApiException(
        'Failed to load articles (HTTP ${response.statusCode})',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const NewsApiException('Unexpected response format from server');
    }

    return decoded
        .whereType<Map<String, dynamic>>()
        .map(Article.fromJson)
        .toList();
  }

  /// Optionally fetches the current temperature in Lilongwe from Open-Meteo.
  /// Returns `null` silently on any error so the header never blocks or shows fake data.
  Future<int?> fetchLilongweTempC() async {
    try {
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
        '?latitude=-13.9626&longitude=33.7741&current=temperature_2m',
      );
      final response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body);
      if (data is Map<String, dynamic>) {
        final current = data['current'];
        if (current is Map<String, dynamic>) {
          final temp = current['temperature_2m'];
          if (temp is num) return temp.round();
        }
      }
    } catch (_) {
      // Weather is strictly supplementary; fail silently.
    }
    return null;
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

class NewsApiException implements Exception {
  const NewsApiException(this.message);
  final String message;

  @override
  String toString() => message;
}
