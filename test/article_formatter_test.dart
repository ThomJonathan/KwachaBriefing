import 'package:flutter_test/flutter_test.dart';
import 'package:newapp/models/article.dart';
import 'package:newapp/screens/readNews.dart';

void main() {
  group('ArticleTextFormatter & HTML Decoding', () {
    test('decodes HTML quotation marks and entities correctly', () {
      const raw =
          '&ldquo;Malawi is moving forward,&rdquo; said President Chakwera &amp; VP. Total cost: &#8220;MK 50 billion&#8221; &ndash; 15% increase.';
      final decoded = Article.decodeHtmlEntities(raw);

      expect(decoded, contains('“Malawi is moving forward,”'));
      expect(decoded, contains('Chakwera & VP'));
      expect(decoded, contains('“MK 50 billion” – 15% increase'));
    });

    test('tokenizes URLs, currency amounts, and percentages correctly', () {
      const sample =
          'Government allocated K100 million (\$120,000) for the project. Over 5,000 citizens visited https://mwnation.com for 25% growth.';

      final tokens = ArticleTextFormatter.tokenize(sample);

      expect(tokens, isNotEmpty);

      final urlTokens = tokens.where((t) => t.type == TokenType.url).toList();
      expect(urlTokens.length, 1);
      expect(urlTokens.first.text, 'https://mwnation.com');
      expect(urlTokens.first.url, 'https://mwnation.com');

      final amountTokens =
          tokens.where((t) => t.type == TokenType.amount).toList();
      expect(amountTokens.length, 2);
      expect(amountTokens.map((t) => t.text), containsAll(['K100 million', '\$120,000']));

      final numberTokens =
          tokens.where((t) => t.type == TokenType.number).toList();
      expect(numberTokens.length, 2);
      expect(numberTokens.map((t) => t.text), containsAll(['5,000', '25%']));
    });

    test('calculates reading time and figures count', () {
      const text =
          'The ministry announced MK 50 billion in funding for 2026. This represents a 15% increase across 12 districts.';
      final figures = ArticleTextFormatter.countFigures(text);
      expect(figures, greaterThanOrEqualTo(3));

      final readTime = ArticleTextFormatter.readingTimeMinutes(text);
      expect(readTime, greaterThanOrEqualTo(1));
    });
  });
}
