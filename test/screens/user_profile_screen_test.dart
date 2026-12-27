import 'dart:io';

import 'package:anispark/screens/profile_screen.dart';
import 'package:anispark/screens/user_profile_screen.dart';
import 'package:anispark/services/api_cache.dart';
import 'package:anispark/utils/translations.dart';
import 'package:anispark/widgets/detail/detail_labels.dart';
import 'package:anispark/widgets/profile/profile_card.dart';
import 'package:anispark/widgets/skeletons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_auth_service.dart';
import '../helpers/memory_cache_store.dart';
import 'screen_harness.dart';

/// Tall enough for the whole page: what is below the fold isn't built.
void _tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  final offline = OfflineHttpOverrides();
  late ApiCache cache;

  setUpAll(() => HttpOverrides.global = offline);

  setUp(() {
    offline.requests = 0;
    cache = ApiCache(MemoryCacheStore());
  });

  Future<void> pumpProfile(WidgetTester tester) async {
    await tester.pumpWidget(screenApp(
      const UserProfileScreen(userId: 7, name: 'faye'),
      cache: cache,
    ));
    // The profile loads from a post-frame callback.
    await tester.pump();
    await tester.pump();
  }

  testWidgets('shows an error with retry when offline and nothing is cached',
      (tester) async {
    await pumpProfile(tester);

    expect(find.text(loadErrorText), findsOneWidget);
    expect(offline.requests, 2, reason: 'profile and recent activity');

    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(offline.requests, 4);
    expect(find.text(loadErrorText), findsOneWidget);
  });

  testWidgets('shows the cached profile and activity when offline',
      (tester) async {
    _tallScreen(tester);
    await cache.write('anon:profile:7', {
      'id': 7,
      'name': 'Faye Valentine',
      'isFollowing': false,
      'isFollower': false,
    });
    final createdAt = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 60;
    await cache.write('anon:activity:7', [
      {'id': 1, 'type': 'TEXT', 'text': 'Jackpot!', 'createdAt': createdAt},
    ]);

    await pumpProfile(tester);

    expect(find.text('Faye Valentine'), findsOneWidget);
    expect(find.text('Jackpot!'), findsOneWidget);
    expect(find.text(loadErrorText), findsNothing);
  });

  testWidgets('shows only their latest three activities', (tester) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await cache.write('anon:profile:7', {'id': 7, 'name': 'Faye Valentine', 'isFollowing': false, 'isFollower': false});
    final createdAt = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 60;
    await cache.write('anon:activity:7', [
      {}, // a kind the query asks nothing of
      for (var i = 1; i <= 5; i++) {'id': i, 'type': 'TEXT', 'text': 'Post $i', 'createdAt': createdAt},
    ]);

    await pumpProfile(tester);

    for (var i = 1; i <= 3; i++) {
      expect(find.text('Post $i'), findsOneWidget);
    }
    expect(find.text('Post 4'), findsNothing);
  });

  testWidgets('the genres they watch most say so, each in its own colour', (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await cache.write('anon:profile:7', {
      'id': 7,
      'name': 'Faye Valentine',
      'isFollowing': false,
      'isFollower': false,
      'statistics': {
        'anime': {
          'genres': [
            {'genre': 'Action', 'count': 12},
            {'genre': 'Romance', 'count': 30},
          ],
        },
      },
    });

    await pumpProfile(tester);

    expect(find.text(tr('profile_top_genres', 'English')), findsOneWidget);
    final chips = find.byType(GenreChips);
    expect(tester.widget<GenreChips>(chips).genres, ['Romance', 'Action'], reason: 'most watched first');
  });

  testWidgets('shows the shape of a profile while it loads, its banner across the very top', (tester) async {
    await tester.pumpWidget(screenApp(
      const UserProfileScreen(userId: 7, name: 'faye'),
      cache: cache,
    ));

    final loading = find.byKey(const ValueKey('uprof-loading'));
    expect(loading, findsOneWidget);
    final banner = tester.getRect(find.descendant(of: loading, matching: find.byType(SkeletonBox)).first);
    expect(banner.top, 0, reason: 'from the top edge, as the card has it');
    expect(banner.width, tester.getSize(find.byType(UserProfileScreen)).width);
    // Let the failed requests settle.
    await tester.pump();
    await tester.pump();
  });

  testWidgets("a friend's favourites follow the tab, and stay put on Manga without favourite manga", (tester) async {
    _tallScreen(tester);
    Map<String, dynamic> media(int id, String title) => {
          'id': id,
          'title': {'romaji': title, 'english': title},
          'coverImage': {'large': null},
        };
    await cache.write('anon:profile:7', {
      'id': 7,
      'name': 'Faye Valentine',
      'isFollowing': false,
      'isFollower': false,
      'statistics': {
        'anime': {'count': 5},
      },
      'favourites': {
        'anime': {'nodes': [media(1, 'Cowboy Bebop')]},
        'manga': {'nodes': [media(2, 'Vagabond')]},
      },
    });
    await pumpProfile(tester);
    expect(find.text('FAVORITE ANIME'), findsOneWidget);
    expect(find.text('FAVORITE MANGA'), findsNothing, reason: 'one row of favourites, not two');

    await tester.tap(find.text('Manga').first);
    await tester.pumpAndSettle();
    expect(find.text('FAVORITE MANGA'), findsOneWidget);
    expect(find.text('Vagabond'), findsOneWidget);
    expect(find.text('Cowboy Bebop'), findsNothing);
  });

  testWidgets("a friend's stats and tabs are where one's own profile has them", (tester) async {
    tester.view.physicalSize = const Size(393, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const statistics = {
      'anime': {'count': 5, 'meanScore': 80, 'episodesWatched': 60, 'minutesWatched': 1440},
      'manga': {'count': 2, 'meanScore': 70, 'chaptersRead': 30, 'volumesRead': 3},
    };
    List<Rect> places() => [
          for (var i = 0; i < 3; i++) tester.getRect(find.byKey(ValueKey('profile-stat-$i'))),
          tester.getRect(find.text('Anime').first),
          tester.getRect(find.text('Manga').first),
          tester.getRect(find.byType(ProfileCard)),
        ];
    double buttonTop(String label) =>
        tester.getTopLeft(find.ancestor(of: find.text(label), matching: find.byType(Container)).first).dy;

    await tester.pumpWidget(appWith(
      const ProfileScreen(),
      cache: cache,
      auth: FakeAuthService(fakeToken: 'token', fakeUser: {'id': 1, 'name': 'Spike', 'statistics': statistics}),
    ));
    await tester.pumpAndSettle();
    final own = places();
    expect(buttonTop('Settings'), ProfileCard.bannerHeight(tester.element(find.byType(ProfileCard))) + 15,
        reason: 'close under the banner');

    await cache.write('anon:profile:7', {
      'id': 7,
      'name': 'Faye',
      'isFollowing': false,
      'isFollower': false,
      // One digit, like the other's: the wide test font would wrap the line.
      'followingCount': 2,
      'followersCount': 4,
      'statistics': statistics,
    });
    await tester.pumpWidget(const SizedBox());
    await pumpProfile(tester);
    await tester.pumpAndSettle();
    expect(places(), own);
  });

  testWidgets('the list sheet shows the shape of its rows, not a spinner, while it loads', (tester) async {
    await cache.write('anon:profile:7', {
      'id': 7,
      'name': 'Faye Valentine',
      'isFollowing': false,
      'isFollower': false,
      'statistics': {
        'anime': {'count': 5},
      },
    });
    await pumpProfile(tester);

    await tester.tap(find.text('5 anime'));
    await tester.pump();

    final rows = tester.widget<ListSkeleton>(find.byType(ListSkeleton));
    expect(rows.coverSize, const Size(46, 64), reason: 'the size of the covers in this sheet');
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpAndSettle();
    expect(find.byType(ListSkeleton), findsNothing);
    expect(find.text(loadErrorText), findsOneWidget);
  });

  testWidgets('an avatar that flies here lands where the card will have it, then on the card', (tester) async {
    const tag = 'person:feed-1:7';
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 47);
    addTearDown(tester.view.reset);
    await cache.write('anon:profile:7', {
      'id': 7,
      'name': 'Faye Valentine',
      'isFollowing': false,
      'isFollower': false,
    });
    await tester.pumpWidget(screenApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const UserProfileScreen(
                userId: 7,
                name: 'faye',
                avatarUrl: 'https://img.example/faye.png',
                heroTag: tag,
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
      cache: cache,
    ));
    final avatar = find.descendant(of: find.byType(UserProfileScreen), matching: find.byType(Hero));

    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('uprof-loading')), findsOneWidget, reason: 'the placeholder holds the landing spot');
    expect(tester.widget<Hero>(avatar).tag, tag);
    // The placeholder puts it where the card says its avatar goes.
    final expected = ProfileCard.avatarRect(tester.element(find.byType(UserProfileScreen)));
    Matcher near(Rect rect) => within<Rect>(distance: 0.01, from: rect);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const ValueKey('uprof-loading')), findsNothing);
    expect(find.text('Faye Valentine'), findsWidgets);
    expect(tester.widget<Hero>(avatar).tag, tag, reason: 'so the avatar can fly back');
    expect(tester.getRect(avatar), near(expected), reason: 'the card has it where it landed');
  });
}
