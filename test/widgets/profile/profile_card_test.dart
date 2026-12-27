import 'package:anispark/widgets/app_image.dart';
import 'package:anispark/widgets/blurred_backdrop.dart';
import 'package:anispark/widgets/profile/avatar_viewer.dart';
import 'package:anispark/widgets/profile/profile_card.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _avatar = 'https://img.example/avatar.jpg';
const _banner = 'https://img.example/banner.jpg';

const _animeStats = {
  'count': 321,
  'meanScore': 78.4,
  'episodesWatched': 4567,
  'minutesWatched': 17856,
  'genres': [
    {'genre': 'Drama', 'count': 3},
    {'genre': 'Action', 'count': 9},
  ],
};
const _mangaStats = {'count': 12, 'meanScore': 0, 'chaptersRead': 890, 'volumesRead': 34};

void main() {
  Future<void> pumpCard(
    WidgetTester tester, {
    String? banner,
    String? avatar = _avatar,
    String? scoreFormat,
    ValueChanged<String>? onCountTap,
    double width = 800,
  }) async {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ProfileCard(
            name: 'Faye',
            lang: 'en',
            avatarUrl: avatar,
            bannerUrl: banner,
            animeStats: _animeStats,
            mangaStats: _mangaStats,
            scoreFormat: scoreFormat,
            onCountTap: onCountTap,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Iterable<String> networkImages(WidgetTester tester) =>
      tester.widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage)).map((image) => image.imageUrl);

  testWidgets('laid out like X: banner across the top, avatar on its edge, buttons under it at the right',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ProfileCard(
            name: 'Faye',
            lang: 'en',
            avatarUrl: _avatar,
            bannerUrl: _banner,
            animeStats: _animeStats,
            mangaStats: _mangaStats,
            actions: [ProfileCard.secondaryButton(label: 'Settings', onPressed: () {})],
            followingCount: 8,
            followersCount: 7,
          ),
        ),
      ),
    ));
    await tester.pump();

    final card = tester.getRect(find.byType(ProfileCard));
    final banner = tester.getRect(find.byType(AppImage));
    expect(banner.top, card.top);
    expect(banner.width, 800, reason: 'edge to edge');
    expect(banner.height, closeTo(800 / 3, 0.5), reason: 'a thin banner, a third of the width');

    final avatar = tester.getRect(find.byType(CircleAvatar));
    expect(avatar.top, lessThan(banner.bottom));
    expect(avatar.bottom, greaterThan(banner.bottom), reason: 'sitting on the banner edge');

    final settings = tester.getRect(find.text('Settings'));
    expect(settings.top, greaterThan(banner.bottom), reason: 'under the banner, not on it');
    expect(settings.right, greaterThan(700), reason: 'at the right');

    expect(find.text('8 Following', findRichText: true), findsOneWidget);
    expect(find.text('7 Followers', findRichText: true), findsOneWidget);
    expect(find.text('Faye'), findsOneWidget);
    expect(find.textContaining('@'), findsNothing, reason: 'AniList has one name for each person');
  });

  testWidgets('"Follows you" sits beside the name, and never past the edge', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<(Rect, Rect)> rects(String name) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProfileCard(name: name, lang: 'en', bannerUrl: _banner, nameTag: 'Follows you'),
          ),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
      return (tester.getRect(find.text(name)), tester.getRect(find.text('Follows you')));
    }

    final (name, tag) = await rects('Faye');
    expect(tag.left, greaterThan(name.right));
    expect(tag.center.dy, closeTo(name.center.dy, 2));

    final (longName, longTag) = await rects('TwentyCharactersName');
    expect(longName.right, lessThanOrEqualTo(393 - 16));
    expect(longTag.right, lessThanOrEqualTo(393 - 16));
  });

  group('the name is close to the avatar, and nothing sits on anything', () {
    Future<void> pumpCard(WidgetTester tester, {required String name, double? actionsTop, String? nameTag}) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final button = ProfileCard.secondaryButton(label: 'Settings', icon: Icons.settings_outlined, onPressed: () {});
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: actionsTop == null
                ? ProfileCard(name: name, lang: 'en', bannerUrl: _banner, nameTag: nameTag, actions: [button])
                : ProfileCard(name: name, lang: 'en', bannerUrl: _banner, actionsTop: actionsTop, actions: [button]),
          ),
        ),
      ));
      // Not pumpAndSettle: the developer's badge never stops shining.
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    }

    Rect buttonRect(WidgetTester tester) =>
        tester.getRect(find.ancestor(of: find.text('Settings'), matching: find.byType(Container)).first);

    for (final name in ['Faye', 'TwentyCharactersName', 't4kina']) {
      for (final actionsTop in [null, 34.0]) {
        testWidgets('$name, buttons at ${actionsTop ?? 'their usual place'}', (tester) async {
          await pumpCard(tester, name: name, actionsTop: actionsTop, nameTag: 'Follows you');

          final banner = tester.getRect(find.byType(AppImage));
          final avatar = tester.getRect(find.byType(CircleAvatar));
          final button = buttonRect(tester);
          final text = tester.getRect(find.text(name));
          expect(button.top - banner.bottom, actionsTop ?? 10);
          expect(text.top - avatar.bottom, inInclusiveRange(4, 12));
          expect(text.overlaps(button), isFalse);
          expect(text.right, lessThanOrEqualTo(393 - 16));
          if (actionsTop == null) {
            expect(tester.getRect(find.text('Follows you')).overlaps(button), isFalse);
          }
        });
      }
    }
  });

  testWidgets('the buttons and the stats have room above them', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ProfileCard(
            name: 'Faye',
            lang: 'en',
            bannerUrl: _banner,
            animeStats: _animeStats,
            mangaStats: _mangaStats,
            actionsTop: 34,
            actions: [
              ProfileCard.roundButton(icon: Icons.more_horiz, tooltip: 'More', onPressed: () {}),
            ],
            followingCount: 8,
            followersCount: 7,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final banner = tester.getRect(find.byType(AppImage));
    final button = tester.getRect(find.ancestor(of: find.byIcon(Icons.more_horiz), matching: find.byType(Container)).first);
    final follows = tester.getRect(find.textContaining('Following', findRichText: true).first);
    final stats = tester.getRect(find.byKey(const ValueKey('profile-stat-0')));
    expect(button.top - banner.bottom, 34);
    expect(tester.getRect(find.text('Faye')).right, lessThan(button.left), reason: 'still clear of the name');
    expect(stats.top - follows.bottom, 16);
  });

  testWidgets('pulled down past the top, the background stretches up instead of leaving a gap', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CustomScrollView(
          controller: scroll,
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(
              child: ProfileCard(name: 'Faye', lang: 'en', avatarUrl: _avatar, scrollController: scroll),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 2000)),
          ],
        ),
      ),
    ));
    await tester.pump();
    final resting = tester.getRect(find.byType(BlurredBackdrop));

    final gesture = await tester.startGesture(const Offset(400, 300));
    await gesture.moveBy(const Offset(0, 160));
    await tester.pump();

    final card = tester.getRect(find.byType(ProfileCard));
    final pulled = tester.getRect(find.byType(BlurredBackdrop));
    expect(card.top, greaterThan(20), reason: 'the page was pulled down');
    expect(pulled.top, lessThanOrEqualTo(0.5), reason: 'the background reaches the top of the screen');
    expect(pulled.bottom, closeTo(card.top + resting.height, 0.5), reason: 'it still ends where it did');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(BlurredBackdrop)), resting, reason: 'and settles back');
  });

  testWidgets('sits on the person\'s banner when they have one', (tester) async {
    await pumpCard(tester, banner: _banner);

    expect(networkImages(tester), [_banner]);
    expect(find.byType(BlurredBackdrop), findsNothing);
  });

  testWidgets('the banner runs edge to edge from the top, not as a card', (tester) async {
    await pumpCard(tester, banner: _banner);

    final banner = tester.getRect(find.byType(CachedNetworkImage));
    expect(banner.left, 0);
    expect(banner.right, 800);
    expect(banner.top, 0);
    expect(find.ancestor(of: find.byType(CachedNetworkImage), matching: find.byType(ClipRRect)), findsNothing,
        reason: 'no rounded card corners');
  });

  testWidgets('without a banner, sits on their avatar blurred into colour', (tester) async {
    await pumpCard(tester);

    expect(tester.widget<BlurredBackdrop>(find.byType(BlurredBackdrop)).url, _avatar);
    expect(networkImages(tester), isNot(contains(_banner)));
  });

  testWidgets('without banner or avatar, falls back to the accent', (tester) async {
    await pumpCard(tester, avatar: null);

    expect(find.byType(BlurredBackdrop), findsNothing);
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.text('Faye'), findsOneWidget);
  });

  testWidgets('names the genre they have the most of', (tester) async {
    await pumpCard(tester);

    expect(find.text('Action fan'), findsOneWidget);
  });

  testWidgets('shows the anime stats, and the manga ones once toggled', (tester) async {
    await pumpCard(tester);

    for (final value in ['7.8', '4567', '12.4']) {
      expect(find.text(value), findsOneWidget, reason: value);
    }

    await tester.tap(find.text('Manga'));
    await tester.pumpAndSettle();

    for (final value in ['890', '34', '—']) {
      expect(find.text(value), findsOneWidget, reason: value);
    }
    expect(find.text('4567'), findsNothing);
  });

  testWidgets('shows the mean score in the viewer\'s score format', (tester) async {
    await pumpCard(tester, scoreFormat: 'POINT_100');

    expect(find.text('78'), findsOneWidget);
    expect(find.text('7.8'), findsNothing);
  });

  testWidgets('the stats read as value and label in a line, and wrap rather than overflow on a narrow phone',
      (tester) async {
    await pumpCard(tester, width: 320);

    expect(tester.takeException(), isNull);
    for (final label in ['Mean score', 'Episodes', 'Days']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('switching Anime and Manga keeps every stat in its place, whatever the numbers', (tester) async {
    await pumpCard(tester);
    Rect slot(int i) => tester.getRect(find.byKey(ValueKey('profile-stat-$i')));
    final anime = [for (var i = 0; i < 3; i++) slot(i)];

    await tester.tap(find.text('Manga').last);
    await tester.pumpAndSettle();

    expect([for (var i = 0; i < 3; i++) slot(i)], anime);
    expect(find.text('Chapters'), findsOneWidget);
    expect(anime[0].width, closeTo(anime[1].width, 0.5), reason: 'three equal columns');
  });

  testWidgets('the anime and manga counts open their lists', (tester) async {
    final tapped = <String>[];
    await pumpCard(tester, onCountTap: tapped.add);

    await tester.tap(find.text('12 manga'));
    await tester.tap(find.text('321 anime'));

    expect(tapped, ['MANGA', 'ANIME']);
  });

  testWidgets('a tap on the avatar opens it large, and a tap closes it', (tester) async {
    await pumpCard(tester);

    await tester.tap(find.byType(CircleAvatar));
    await tester.pumpAndSettle();

    expect(find.byType(AvatarViewer), findsOneWidget);
    final image = tester.widget<CachedNetworkImage>(
      find.descendant(of: find.byType(AvatarViewer), matching: find.byType(CachedNetworkImage)),
    );
    expect(image.imageUrl, _avatar);
    expect(
      tester.getSize(find.descendant(of: find.byType(AvatarViewer), matching: find.byType(CachedNetworkImage))).width,
      greaterThan(ProfileCard.avatarSize * 4),
      reason: 'as large as the screen allows',
    );

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarViewer), findsNothing);
  });

  testWidgets('without a picture there is nothing to open', (tester) async {
    await pumpCard(tester, avatar: null);

    await tester.tap(find.byType(CircleAvatar));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarViewer), findsNothing);
  });
}
