import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

Widget buildPlatformImage({
  required String imageUrl,
  required int? memCacheWidth,
  required int? memCacheHeight,
  required Widget placeholder,
  required Widget fallback,
  required VoidCallback onError,
}) {
  return CachedNetworkImage(
    imageUrl: imageUrl,
    fit: BoxFit.cover,
    width: double.infinity,
    height: double.infinity,
    memCacheWidth: memCacheWidth,
    memCacheHeight: memCacheHeight,
    fadeInDuration: const Duration(milliseconds: 200),
    placeholder: (_, _) => placeholder,
    errorWidget: (_, _, _) {
      onError();
      return fallback;
    },
  );
}
