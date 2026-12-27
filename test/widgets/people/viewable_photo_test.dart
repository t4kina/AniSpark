import 'dart:ui' as ui;

import 'package:anispark/widgets/people/viewable_photo.dart';
import 'package:anispark/widgets/profile/avatar_viewer.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpPhoto(WidgetTester tester, {String? url = 'https://img.example/1.jpg', ui.Image? image}) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 120,
          height: 180,
          child: ViewablePhoto(
            url: url,
            label: 'Faye',
            borderRadius: BorderRadius.circular(14),
            child: RawImage(image: image, fit: BoxFit.cover),
          ),
        ),
      ),
    ));
    await tester.tap(find.byType(ViewablePhoto));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Size viewed(WidgetTester tester) => tester
      .getSize(find.descendant(of: find.byType(AvatarViewer), matching: find.byType(CachedNetworkImage)));

  testWidgets('opens whole, in the shape of the photo rather than of its crop on the page', (tester) async {
    final image = (await tester.runAsync(() => createTestImage(width: 100, height: 125)))!;
    addTearDown(image.dispose);
    await pumpPhoto(tester, image: image);

    expect(viewed(tester).width, 393 - 48);
    expect(viewed(tester).aspectRatio, closeTo(100 / 125, 0.01));
  });

  testWidgets('a very tall photo still fits the screen', (tester) async {
    final image = (await tester.runAsync(() => createTestImage(width: 100, height: 400)))!;
    addTearDown(image.dispose);
    await pumpPhoto(tester, image: image);

    expect(viewed(tester).height, lessThan(852));
    expect(viewed(tester).aspectRatio, closeTo(1 / 4, 0.01));
  });

  testWidgets('before the photo has loaded, opens in the usual shape of one', (tester) async {
    await pumpPhoto(tester);

    expect(viewed(tester).aspectRatio, closeTo(2 / 3, 0.01));
  });

  testWidgets('without a photo there is nothing to open', (tester) async {
    await pumpPhoto(tester, url: null);

    expect(find.byType(AvatarViewer), findsNothing);
  });
}
