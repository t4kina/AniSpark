import 'package:anispark/widgets/detail/detail_header.dart';
import 'package:flutter/material.dart';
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
}
