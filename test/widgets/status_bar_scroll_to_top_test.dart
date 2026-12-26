import 'package:anispark/widgets/status_bar_scroll_to_top.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<ScrollController> pumpList(WidgetTester tester, TargetPlatform platform) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(platform: platform),
      home: MediaQuery(
        data: const MediaQueryData(size: Size(400, 800), padding: EdgeInsets.only(top: 47)),
        child: StatusBarScrollToTop(
          controller: scroll,
          child: Scaffold(
            body: ListView.builder(
              controller: scroll,
              itemCount: 100,
              itemBuilder: (_, i) => SizedBox(height: 80, child: Text('row $i')),
            ),
          ),
        ),
      ),
    ));
    scroll.jumpTo(2000);
    await tester.pump();
    return scroll;
  }

  testWidgets('on iPhone, a tap on the status bar scrolls back to the top', (tester) async {
    final scroll = await pumpList(tester, TargetPlatform.iOS);

    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();

    expect(scroll.offset, 0);
  });

  testWidgets('a tap below the status bar does not', (tester) async {
    final scroll = await pumpList(tester, TargetPlatform.iOS);

    await tester.tapAt(const Offset(200, 300));
    await tester.pumpAndSettle();

    expect(scroll.offset, 2000);
  });

  testWidgets('on Android, where it is no convention, nothing happens', (tester) async {
    final scroll = await pumpList(tester, TargetPlatform.android);

    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();

    expect(scroll.offset, 2000);
  });
}
