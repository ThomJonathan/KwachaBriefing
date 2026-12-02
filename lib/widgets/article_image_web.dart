import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

@JS('document.createElement')
external JSObject _createElement(String tag);

extension type _HtmlImgElement(JSObject _) implements JSObject {
  external set src(String value);
  external set alt(String value);
  external set referrerPolicy(String value);
  external set loading(String value);
  external set onload(JSFunction? callback);
  external set onerror(JSFunction? callback);
  external _CssStyleDeclaration get style;
}

extension type _CssStyleDeclaration(JSObject _) implements JSObject {
  external set width(String value);
  external set height(String value);
  external set objectFit(String value);
  external set display(String value);
}

Widget buildPlatformImage({
  required String imageUrl,
  required int? memCacheWidth,
  required int? memCacheHeight,
  required Widget placeholder,
  required Widget fallback,
  required VoidCallback onError,
}) {
  return _WebNetworkImage(
    imageUrl: imageUrl,
    placeholder: placeholder,
    fallback: fallback,
    onError: onError,
  );
}

class _WebNetworkImage extends StatefulWidget {
  const _WebNetworkImage({
    required this.imageUrl,
    required this.placeholder,
    required this.fallback,
    required this.onError,
  });

  final String imageUrl;
  final Widget placeholder;
  final Widget fallback;
  final VoidCallback onError;

  @override
  State<_WebNetworkImage> createState() => _WebNetworkImageState();
}

class _WebNetworkImageState extends State<_WebNetworkImage> {
  static int _counter = 0;
  late String _viewType;
  bool _failed = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _registerView();
  }

  @override
  void didUpdateWidget(covariant _WebNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _failed = false;
      _loaded = false;
      _registerView();
    }
  }

  void _registerView() {
    _counter += 1;
    final viewType = 'kb-img-$_counter';
    _viewType = viewType;

    ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
      final img = _HtmlImgElement(_createElement('img'));
      img.referrerPolicy = 'no-referrer';
      img.loading = 'lazy';
      img.alt = '';
      img.style.width = '100%';
      img.style.height = '100%';
      img.style.objectFit = 'cover';
      img.style.display = 'block';
      img.onload = (() {
        if (mounted && _viewType == viewType) {
          setState(() => _loaded = true);
        }
      }).toJS;
      img.onerror = (() {
        widget.onError();
        if (mounted && _viewType == viewType) {
          setState(() => _failed = true);
        }
      }).toJS;
      img.src = widget.imageUrl;
      return img;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return widget.fallback;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!_loaded) widget.placeholder,
        IgnorePointer(
          child: HtmlElementView(viewType: _viewType),
        ),
      ],
    );
  }
}
