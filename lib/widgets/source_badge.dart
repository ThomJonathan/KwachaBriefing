import 'package:flutter/material.dart';
import 'package:newapp/theme/app_theme.dart';

/// Compact circular publisher monogram badge matching the editorial cards.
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

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(sourceSlug, sourceName);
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
