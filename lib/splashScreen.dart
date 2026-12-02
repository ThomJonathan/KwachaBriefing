// lib/splashScreen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:newapp/screens/homepage.dart';
import 'package:newapp/theme/app_theme.dart';

/// Brand splash: a flat masthead-red canvas with the white mark, the wordmark,
/// the tagline and a bottom loading line that animates until start-up work
/// finishes and then transitions straight to the home page.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.onLoad});

  /// Optional start-up work awaited before finishing the splash screen.
  final Future<void> Function()? onLoad;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  /// Minimum time the splash stays on screen so the intro and loader read.
  static const _minHold = Duration(milliseconds: 2800);
  static const _introDuration = Duration(milliseconds: 1200);
  static const _loaderDelay = Duration(milliseconds: 420);
  static const _finishDuration = Duration(milliseconds: 320);
  static const _pulseDuration = Duration(milliseconds: 1050);

  static const _loaderWidth = 140.0;
  static const _loaderHeight = 2.5;

  /// White-on-red tones.
  static const _onRed = Color(0xFFFFFFFF);
  static const _onRedSoft = Color(0xE6FFFFFF);
  static const _onRedFaint = Color(0x33FFFFFF);

  late final AnimationController _intro;
  late final AnimationController _progress;
  late final AnimationController _pulse;

  late final Animation<double> _markFade;
  late final Animation<double> _markScale;
  late final Animation<double> _wordFade;
  late final Animation<Offset> _wordSlide;
  late final Animation<double> _taglineFade;
  late final Animation<double> _loaderFade;

  bool _isFinishing = false;

  @override
  void initState() {
    super.initState();

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.red,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );

    _intro = AnimationController(
      vsync: this,
      duration: _introDuration,
    )..forward();

    _progress = AnimationController(vsync: this);
    _pulse = AnimationController(
      vsync: this,
      duration: _pulseDuration,
    )..repeat();

    _markFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0, 0.45, curve: Curves.easeOut),
    );
    _markScale = Tween<double>(begin: 0.92, end: 1).animate(
      CurvedAnimation(
        parent: _intro,
        curve: const Interval(0, 0.6, curve: Curves.easeOutCubic),
      ),
    );
    _wordFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.2, 0.7, curve: Curves.easeOut),
    );
    _wordSlide = Tween<Offset>(
      begin: const Offset(0.06, 0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _intro,
        curve: const Interval(0.2, 0.75, curve: Curves.easeOutCubic),
      ),
    );
    _taglineFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.5, 0.9, curve: Curves.easeOut),
    );
    _loaderFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.35, 0.7, curve: Curves.easeOut),
    );

    _startProgress();
    _bootstrap();
  }

  Future<void> _startProgress() async {
    await Future<void>.delayed(_loaderDelay);
    if (!mounted || _isFinishing) return;
    await _progress.animateTo(
      0.88,
      duration: _minHold - _loaderDelay,
      curve: Curves.easeInOut,
    );
  }

  Future<void> _bootstrap() async {
    // Hook real start-up work in via widget.onLoad (prefs, first fetch, auth
    // check) so the splash stays animated until ready, then opens HomePage.
    final minHold = Future<void>.delayed(_minHold);
    final startup = widget.onLoad?.call() ?? Future<void>.value();
    await Future.wait<void>([minHold, startup]);
    if (!mounted) return;

    _isFinishing = true;
    await _progress.animateTo(
      1.0,
      duration: _finishDuration,
      curve: Curves.easeOutCubic,
    );
    if (!mounted) return;

    _pulse.stop();
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) => const HomePage(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _intro.dispose();
    _progress.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.red,
      body: SizedBox.expand(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              children: [
                const Spacer(flex: 5),
                _buildLockup(),
                const Spacer(flex: 4),
                _buildProgress(),
                const SizedBox(height: 34),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLockup() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FadeTransition(
          opacity: _markFade,
          child: ScaleTransition(
            scale: _markScale,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // White tile with the red K.
                Container(
                  width: 62,
                  height: 62,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      'K',
                      style: AppText.serif(
                        36,
                        weight: FontWeight.w700,
                        color: AppColors.red,
                        height: 1,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                // KWACHA / BRIEFING lockup.
                SlideTransition(
                  position: _wordSlide,
                  child: FadeTransition(
                    opacity: _wordFade,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'KWACHA',
                          style: AppText.serif(
                            29,
                            weight: FontWeight.w700,
                            color: _onRed,
                            height: 1,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'BRIEFING',
                          style: TextStyle(
                            color: _onRedSoft,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 4.2,
                            height: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 26),
        FadeTransition(
          opacity: _taglineFade,
          child: const Text(
            'News from trusted voices',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _onRedSoft,
              fontSize: 13,
              height: 1.4,
              letterSpacing: 0.1,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProgress() {
    return FadeTransition(
      opacity: _loaderFade,
      child: SizedBox(
        width: _loaderWidth,
        height: _loaderHeight,
        child: ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(2)),
          child: AnimatedBuilder(
            animation: Listenable.merge([_progress, _pulse]),
            builder: (context, _) {
              final progress = _progress.value.clamp(0.0, 1.0);
              final sweepT = Curves.easeInOut.transform(_pulse.value);
              const pulseWidth = 34.0;
              final pulseLeft =
                  -pulseWidth + (_loaderWidth + pulseWidth) * sweepT;
              final pulseOpacity = progress >= 0.88
                  ? (1.0 - ((progress - 0.88) / 0.12)).clamp(0.0, 1.0)
                  : 1.0;

              return Stack(
                children: [
                  const Positioned.fill(
                    child: ColoredBox(color: _onRedFaint),
                  ),
                  if (pulseOpacity > 0)
                    Positioned(
                      key: const Key('splash-progress-pulse'),
                      left: pulseLeft,
                      top: 0,
                      bottom: 0,
                      width: pulseWidth,
                      child: ColoredBox(
                        color: _onRed.withValues(alpha: 0.45 * pulseOpacity),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      key: const Key('splash-progress-fill'),
                      width: _loaderWidth * progress,
                      height: _loaderHeight,
                      color: _onRed,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
