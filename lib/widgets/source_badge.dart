import 'package:flutter/material.dart';
import 'package:newapp/theme/app_theme.dart';

/// Publisher logo icon / monogram badge indicating news origin.
class SourceBadge extends StatelessWidget {
  const SourceBadge({
    super.key,
    required this.sourceSlug,
    required this.sourceName,
    this.size = 18,
    this.borderedOnDark = false,
  });

  final String sourceSlug;
  final String sourceName;
  final double size;
  final bool borderedOnDark;

  static String? assetFor(String slug, String name) {
    final s = slug.toLowerCase().trim();
    final n = name.toLowerCase().trim();

    if (s.contains('zodiak') || n.contains('zodiak')) {
      return 'assets/logos/zodiak.png';
    }
    if (s.contains('nyasa') || n.contains('nyasa')) {
      return 'assets/logos/nyasa_times.png';
    }
    if (s.contains('voice') || n.contains('voice')) {
      return 'assets/logos/malawi_voice.png';
    }
    if (s.contains('malawi24') ||
        s.contains('malawi-24') ||
        n.contains('malawi 24') ||
        n.contains('malawi24')) {
      return 'assets/logos/malawi24.jpeg';
    }
    if (s.contains('nation') || n.contains('nation')) {
      return 'assets/logos/nation.jpeg';
    }
    if (s.contains('times') || n.contains('times')) {
      return 'assets/logos/times360.jpeg';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final assetPath = assetFor(sourceSlug, sourceName);
    final fallbackStyle = _styleFor(sourceSlug, sourceName);

    final borderDecoration = borderedOnDark
        ? Border.all(color: Colors.white, width: 1.2)
        : Border.all(color: AppColors.hairline, width: 0.8);

    if (assetPath != null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: borderDecoration,
        ),
        child: ClipOval(
          child: Image.asset(
            assetPath,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) =>
                _buildMonogram(fallbackStyle),
          ),
        ),
      );
    }

    return _buildMonogram(fallbackStyle);
  }

  Widget _buildMonogram(({Color color, String initials}) style) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: style.color,
        shape: BoxShape.circle,
        border: borderedOnDark
            ? Border.all(color: Colors.white, width: 1.2)
            : null,
      ),
      child: Text(
        style.initials,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          height: 1,
        ),
      ),
    );
  }

  static ({Color color, String initials}) _styleFor(
    String slug,
    String name,
  ) {
    switch (slug) {
      case 'zodiak':
        return (color: const Color(0xFF1565C0), initials: 'Z');
      case 'nation':
        return (color: const Color(0xFF1E7E48), initials: 'TN');
      case 'times-360':
        return (color: const Color(0xFFD97706), initials: 'T3');
      case 'nyasa-times':
        return (color: const Color(0xFF6D28D9), initials: 'NT');
      case 'malawi-voice':
        return (color: const Color(0xFF0F766E), initials: 'MV');
      case 'malawi24':
        return (color: AppColors.red, initials: 'M24');
      default:
        final words = name
            .trim()
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .toList();
        final initials = words.isEmpty
            ? 'KB'
            : words.length == 1
                ? words.first.substring(0, words.first.length >= 2 ? 2 : 1)
                : '${words.first[0]}${words[1][0]}';
        return (color: AppColors.inkSoft, initials: initials.toUpperCase());
    }
  }
}
