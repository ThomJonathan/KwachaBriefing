import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newapp/screens/homepage.dart';
import 'package:newapp/splashScreen.dart';

void main() {
  testWidgets('splash lockup sits in the horizontal centre', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
    await tester.pump(const Duration(milliseconds: 1600));

    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final lockup = tester.getCenter(find.byType(Row));
    final tagline = tester.getCenter(find.text('News from trusted voices'));

    expect(lockup.dx, moreOrLessEquals(screen.width / 2, epsilon: 1));
    expect(tagline.dx, moreOrLessEquals(screen.width / 2, epsilon: 1));
    expect(tester.takeException(), isNull);

    // Let the navigation timer fire so no timer is left pending.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  testWidgets('bottom line animates during splash and opens HomePage on finish',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));

    await tester.pump(const Duration(milliseconds: 900));
    final fillEarly =
        tester.getSize(find.byKey(const Key('splash-progress-fill'))).width;
    final pulseEarly =
        tester.getTopLeft(find.byKey(const Key('splash-progress-pulse'))).dx;

    await tester.pump(const Duration(milliseconds: 900));
    final fillMid =
        tester.getSize(find.byKey(const Key('splash-progress-fill'))).width;
    final pulseMid =
        tester.getTopLeft(find.byKey(const Key('splash-progress-pulse'))).dx;

    expect(fillMid, greaterThan(fillEarly));
    expect(pulseMid, isNot(equals(pulseEarly)));
    expect(find.byType(HomePage), findsNothing);

    // Advance past hold (2800ms total) + finish animation (320ms) + route fade.
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pumpAndSettle();

    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byType(SplashScreen), findsNothing);
  });

  testWidgets('waits for onLoad before finishing splash and opening HomePage',
      (tester) async {
    final completer = Completer<void>();

    await tester.pumpWidget(
      MaterialApp(
        home: SplashScreen(onLoad: () => completer.future),
      ),
    );

    // Past minimum hold; onLoad is still pending so splash stays open and
    // pulse remains active.
    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);

    final pulsePos1 =
        tester.getTopLeft(find.byKey(const Key('splash-progress-pulse'))).dx;
    await tester.pump(const Duration(milliseconds: 300));
    final pulsePos2 =
        tester.getTopLeft(find.byKey(const Key('splash-progress-pulse'))).dx;
    expect(pulsePos2, isNot(equals(pulsePos1)));

    // Complete startup loading -> bar finishes and transitions to HomePage.
    completer.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byType(SplashScreen), findsNothing);
  });
}
