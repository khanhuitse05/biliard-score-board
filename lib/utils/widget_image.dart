import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Draws [child] at [width], as tall as it needs to be, and returns it as PNG.
///
/// It is laid out in the overlay but outside the screen, so the image does not
/// depend on the screen size or the scroll position.
Future<Uint8List> renderWidgetToPng(
  BuildContext context,
  Widget child, {
  required double width,
  double pixelRatio = 2,
}) async {
  final boundaryKey = GlobalKey();
  final entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: ExcludeSemantics(
        child: Transform.translate(
          offset: const Offset(100000, 0),
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: width,
            maxWidth: width,
            minHeight: 0,
            maxHeight: double.infinity,
            child: RepaintBoundary(key: boundaryKey, child: child),
          ),
        ),
      ),
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
  try {
    await WidgetsBinding.instance.endOfFrame;
    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  } finally {
    entry
      ..remove()
      ..dispose();
  }
}
