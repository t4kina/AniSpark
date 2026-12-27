import 'dart:ui' as ui;

import 'package:anispark/widgets/detail/detail_header.dart';
import 'package:anispark/widgets/motion/stretchy_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the banner fills the top of the screen, the cover sits in it and the title below', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DetailHeader(
            banner: ColoredBox(key: ValueKey('banner'), color: Colors.green),
            cover: ColoredBox(key: ValueKey('cover'), color: Colors.red),
            info: Text('Title'),
          ),
        ),
      ),
    ));

    final banner = tester.getRect(find.byKey(const ValueKey('banner')));
    final cover = tester.getRect(find.byKey(const ValueKey('cover')));
    final title = tester.getRect(find.text('Title'));

    expect(banner.top, 0);
    expect(banner.width, 393, reason: 'edge to edge');
    expect(banner.height, greaterThan(393 * 0.9), reason: 'about as tall as the screen is wide, not a strip');
    expect(cover.center.dx, closeTo(393 / 2, 0.5));
    expect(cover.top, greaterThan(banner.height / 2), reason: 'the cover sits low, in the banner');
    expect(cover.bottom, greaterThan(banner.bottom), reason: 'and steps just past it');
    expect(title.top, greaterThan(cover.bottom), reason: 'the title comes after the cover');
  });

  testWidgets('no line shows where the banner ends, wherever the page is scrolled to', (tester) async {
    const surface = Color(0xFF14121C);
    const ratio = 3.0;
    tester.view.physicalSize = const Size(393 * ratio, 852 * ratio);
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final boundary = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(colorScheme: const ColorScheme.dark(surface: surface)),
      home: RepaintBoundary(
        key: boundary,
        child: Scaffold(
          body: SingleChildScrollView(
            controller: controller,
            child: DetailHeader(
              // White: whatever leaks through the fade shows the most.
              banner: StretchyBanner(controller: controller, child: const ColoredBox(color: Colors.white)),
              cover: const SizedBox(),
              info: const SizedBox(height: 900),
            ),
          ),
        ),
      ),
    ));

    // Between two physical pixels, both edges are drawn half transparent.
    for (final offset in [0.0, 0.1, 0.17, 0.25, 40.1, 40.17]) {
      controller.jumpTo(offset);
      await tester.pump();
      final seam = ((DetailHeader.bannerHeight - offset) * ratio).round();
      final leak = await tester.runAsync(() async {
        final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: ratio);
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        var most = 0;
        for (var y = seam - 4; y <= seam + 4; y++) {
          final red = bytes.getUint8((y * image.width + 30) * 4);
          most = (red - 0x14).abs() > most ? (red - 0x14).abs() : most;
        }
        image.dispose();
        return most;
      });
      expect(leak, lessThanOrEqualTo(1), reason: 'the banner shows at its edge, scrolled to $offset');
    }
  });
}
