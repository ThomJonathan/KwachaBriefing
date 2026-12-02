import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newapp/widgets/source_badge.dart';

void main() {
  test('SourceBadge maps publisher slugs and names to logo image assets', () {
    expect(
      SourceBadge.assetFor('zodiak', 'Zodiak Online'),
      'assets/logos/zodiak.png',
    );
    expect(
      SourceBadge.assetFor('nation', 'The Nation'),
      'assets/logos/nation.jpeg',
    );
    expect(
      SourceBadge.assetFor('nyasa-times', 'Nyasa Times'),
      'assets/logos/nyasa_times.png',
    );
    expect(
      SourceBadge.assetFor('malawi-voice', 'Malawi Voice'),
      'assets/logos/malawi_voice.png',
    );
    expect(
      SourceBadge.assetFor('malawi24', 'Malawi 24'),
      'assets/logos/malawi24.jpeg',
    );
    expect(
      SourceBadge.assetFor('times-360', 'Times 360'),
      'assets/logos/times360.jpeg',
    );
  });

  testWidgets('SourceBadge renders without throwing for all publishers',
      (tester) async {
    const publishers = [
      (slug: 'zodiak', name: 'Zodiak'),
      (slug: 'nation', name: 'The Nation'),
      (slug: 'times-360', name: 'Times 360'),
      (slug: 'nyasa-times', name: 'Nyasa Times'),
      (slug: 'malawi-voice', name: 'Malawi Voice'),
      (slug: 'malawi24', name: 'Malawi 24'),
      (slug: 'unknown', name: 'Unknown Source'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              for (final p in publishers)
                SourceBadge(sourceSlug: p.slug, sourceName: p.name, size: 24),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(SourceBadge), findsNWidgets(publishers.length));
    expect(tester.takeException(), isNull);
  });
}
