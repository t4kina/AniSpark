import 'package:anispark/screens/profile_screen.dart';
import 'package:anispark/services/api_cache.dart';
import 'package:anispark/widgets/profile/profile_card.dart';
import 'package:anispark/widgets/profile/stats_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_auth_service.dart';
import '../helpers/memory_cache_store.dart';

/// Logged in with a fresh cached profile (nothing is fetched) whose
/// statistics come as AniList sends them: scores on 0–100.
class _StatsAuth extends FakeAuthService {
  _StatsAuth({required String scoreFormat, required List<Map<String, dynamic>> animeScores, List<dynamic>? mangaGenres})
      : super(fakeToken: 'token', fakeUser: {
          'id': 7,
          'name': 'Faye',
          'mediaListOptions': {'scoreFormat': scoreFormat},
          'statistics': {
            'anime': {
              'count': 3,
              'meanScore': 77.0,
              'scores': animeScores,
              'genres': [
                {'genre': 'Drama', 'count': 5, 'meanScore': 70.0},
                {'genre': 'Action', 'count': 2, 'meanScore': 85.0},
              ],
              'releaseYears': [
                {'releaseYear': 2021, 'count': 4},
                {'releaseYear': 1998, 'count': 1},
              ],
            },
            'manga': {'count': 0, 'genres': mangaGenres ?? const []},
          },
        });

  /// Favourites the cached profile has.
  List<dynamic> favoriteAnime = const [];
  List<dynamic> favoriteManga = const [];
  Map<String, dynamic> activityDays = const {};

  @override
  Map<String, dynamic>? get profileExtras => {
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'favoriteAnime': favoriteAnime,
        'favoriteManga': favoriteManga,
        'favoriteCharacters': const [],
        'followersCount': 0,
        'followingCount': 0,
        'activityDays': activityDays,
        'following': const [],
      };
}

Map<String, dynamic> _favourite(int id, String title) => {
      'id': id,
      'title': {'romaji': title, 'english': title},
      'coverImage': {'large': null},
    };

Future<void> _pumpProfile(WidgetTester tester, _StatsAuth auth) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(appWith(const ProfileScreen(), cache: ApiCache(MemoryCacheStore()), auth: auth));
  await tester.pumpAndSettle();
}

/// Opens the summary card titled [title] on its full chart.
Future<void> _open(WidgetTester tester, String title) async {
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the refresh spinner comes down below the status bar, clear of the notch', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 59);
    await _pumpProfile(tester, _StatsAuth(scoreFormat: 'POINT_10', animeScores: const []));

    expect(tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).edgeOffset, 59);
  });

  testWidgets('the favourites follow the tab: Manga shows the favourite manga', (tester) async {
    final auth = _StatsAuth(scoreFormat: 'POINT_10', animeScores: const [])
      ..favoriteAnime = [_favourite(1, 'Frieren')]
      ..favoriteManga = [_favourite(2, 'Berserk')];
    await _pumpProfile(tester, auth);
    expect(find.text('FAVORITE ANIME'), findsOneWidget);
    expect(find.text('Frieren'), findsOneWidget);
    expect(find.text('Berserk'), findsNothing);

    await tester.tap(find.text('Manga').first);
    await tester.pumpAndSettle();

    expect(find.text('FAVORITE MANGA'), findsOneWidget);
    expect(find.text('Berserk'), findsOneWidget);
    expect(find.text('Frieren'), findsNothing);
  });

  testWidgets('without favourite manga, Manga leaves the favourite anime as they are', (tester) async {
    final auth = _StatsAuth(scoreFormat: 'POINT_10', animeScores: const [])..favoriteAnime = [_favourite(1, 'Frieren')];
    await _pumpProfile(tester, auth);

    await tester.tap(find.text('Manga').first);
    await tester.pumpAndSettle();

    expect(find.text('FAVORITE ANIME'), findsOneWidget);
    expect(find.text('Frieren'), findsOneWidget);
  });

  testWidgets('the header melts into the page, with no line drawn under it', (tester) async {
    await _pumpProfile(tester, _StatsAuth(scoreFormat: 'POINT_10', animeScores: const []));

    final headerEnd = tester.getRect(find.byType(ProfileCard)).bottom;
    final linesBelow = [
      for (final line in find.byType(Divider).evaluate())
        tester.getRect(find.byElementPredicate((element) => element == line)).top,
    ].where((top) => top >= headerEnd - 1 && top <= headerEnd + 48);
    expect(linesBelow, isEmpty);
    expect(tester.getTopLeft(find.text('FAVORITE ANIME')).dy - headerEnd, closeTo(24, 0.5),
        reason: 'what follows sits a short way after the header');
  });

  testWidgets('the summary cards say the most at a glance', (tester) async {
    final today = DateTime.now();
    final key = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final auth = _StatsAuth(scoreFormat: 'POINT_10_DECIMAL', animeScores: [
      {'score': 80, 'count': 3},
      {'score': 90, 'count': 1},
    ])
      ..activityDays = {key: 2};
    await _pumpProfile(tester, auth);

    expect(tester.takeException(), isNull);
    expect(find.text('STATS'), findsNothing, reason: 'the cards need no title');
    expect(tester.getTopLeft(find.text('Activity')).dy - tester.getBottomLeft(find.text('No favourites yet').last).dy,
        greaterThanOrEqualTo(24));
    expect(find.text('1'), findsOneWidget, reason: 'one day active this week');
    expect(find.text('day active'), findsOneWidget);
    expect(find.text('Drama'), findsNWidgets(2), reason: 'the top genre, and first in the legend');
    expect(find.text('7.7'), findsNWidgets(2), reason: "the mean score, in the header's stats and on its card");
    expect(find.text('Most given: 8.0'), findsOneWidget);
    expect(find.text('Release years'), findsOneWidget);
    expect(find.text('2020s'), findsOneWidget, reason: 'the decade with most titles');
    expect(find.text('2020–2024'), findsNothing, reason: 'no five-year spans: they read badly and got cut');
    for (final decade in ["'90", "'00", "'10", "'20"]) {
      expect(find.text(decade), findsOneWidget, reason: 'each decade is labelled under its years');
    }
    final paragraph = tester.renderObject<RenderParagraph>(find.text('2020s'));
    expect(paragraph.didExceedMaxLines, isFalse, reason: 'the big value is never cut short');
  });

  testWidgets("the genres card draws its split bar, each part as wide as its genre's share", (tester) async {
    await _pumpProfile(tester, _StatsAuth(scoreFormat: 'POINT_10', animeScores: const []));

    final parts = find.descendant(
      of: find.widgetWithText(SummaryCard, 'Genres'),
      matching: find.byType(ColoredBox),
    );
    expect(parts, findsNWidgets(2));
    final drama = tester.getSize(parts.first);
    final action = tester.getSize(parts.last);
    expect(drama.height, 10);
    expect(action.height, 10);
    expect(drama.width / action.width, closeTo(5 / 2, 0.01));
  });

  testWidgets('the cards follow the tab, and say when a media has nothing', (tester) async {
    await _pumpProfile(
      tester,
      _StatsAuth(scoreFormat: 'POINT_10', animeScores: const [], mangaGenres: [
        {'genre': 'Horror', 'count': 3, 'meanScore': 80.0},
      ]),
    );
    expect(find.text('Horror'), findsNothing);

    await tester.tap(find.text('Manga').first);
    await tester.pumpAndSettle();

    expect(find.text('Horror'), findsNWidgets(2));
    expect(find.text('3 manga'), findsOneWidget);
    expect(find.text('No data'), findsNWidgets(2), reason: 'no manga scores nor eras');
  });

  testWidgets('the cards fit a narrow phone', (tester) async {
    final today = DateTime.now();
    final key = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final auth = _StatsAuth(scoreFormat: 'POINT_10_DECIMAL', animeScores: [
      for (var score = 10; score <= 100; score += 10) {'score': score, 'count': score},
    ])
      ..activityDays = {key: 5};
    tester.view.physicalSize = const Size(320, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(appWith(const ProfileScreen(), cache: ApiCache(MemoryCacheStore()), auth: auth));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Scores'), findsOneWidget);
  });

  testWidgets('score bars are labelled once each, in the user\'s score format', (tester) async {
    await _pumpProfile(
      tester,
      _StatsAuth(scoreFormat: 'POINT_10_DECIMAL', animeScores: [
        for (final score in [60, 65, 70, 75, 100]) {'score': score, 'count': 2},
      ]),
    );
    await _open(tester, 'Scores');

    expect(tester.takeException(), isNull);
    for (final label in ['6.0', '6.5', '7.0', '7.5', '10.0']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('scores are rows of bars, highest first, with how many titles got each', (tester) async {
    await _pumpProfile(
      tester,
      _StatsAuth(scoreFormat: 'POINT_10_DECIMAL', animeScores: [
        {'score': 60, 'count': 1},
        {'score': 85, 'count': 4},
        {'score': 100, 'count': 2},
      ]),
    );
    await _open(tester, 'Scores');

    final highest = tester.getTopLeft(find.text('10.0')).dy;
    final middle = tester.getTopLeft(find.text('8.5')).dy;
    final lowest = tester.getTopLeft(find.text('6.0')).dy;
    expect(highest, lessThan(middle));
    expect(middle, lessThan(lowest));
    expect(find.text('4'), findsOneWidget, reason: 'the count beside its bar');
  });

  testWidgets('a 100-point user reads 100-point labels', (tester) async {
    await _pumpProfile(
      tester,
      _StatsAuth(scoreFormat: 'POINT_100', animeScores: [
        {'score': 65, 'count': 1},
        {'score': 90, 'count': 3},
      ]),
    );
    await _open(tester, 'Scores');

    expect(find.text('65'), findsOneWidget);
    expect(find.text('90'), findsOneWidget);
  });

  testWidgets('many different scores are grouped by whole point', (tester) async {
    await _pumpProfile(
      tester,
      _StatsAuth(scoreFormat: 'POINT_10_DECIMAL', animeScores: [
        for (var score = 61; score <= 80; score++) {'score': score, 'count': 1},
      ]),
    );
    await _open(tester, 'Scores');

    expect(find.text('7.0'), findsOneWidget, reason: '61–70');
    expect(find.text('8.0'), findsOneWidget, reason: '71–80');
    expect(find.text('6.1'), findsNothing);
  });

  testWidgets('genre means use the score format', (tester) async {
    await _pumpProfile(
      tester,
      _StatsAuth(scoreFormat: 'POINT_10_DECIMAL', animeScores: const []),
    );
    await _open(tester, 'Genres');

    expect(find.text('5 anime  ·  7.0 ★'), findsOneWidget);
    expect(find.text('2 anime  ·  8.5 ★'), findsOneWidget);
  });

  testWidgets('the activity card opens a year of activity on the latest weeks', (tester) async {
    await _pumpProfile(
      tester,
      _StatsAuth(scoreFormat: 'POINT_10_DECIMAL', animeScores: const []),
    );
    final heatmap = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter.runtimeType.toString() == '_HeatmapPainter');
    expect(heatmap, findsNothing, reason: 'the profile shows the week alone');

    await _open(tester, 'Activity');

    final rect = tester.getRect(heatmap);
    final screenWidth = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    expect(rect.width, greaterThan(screenWidth), reason: 'a year is wider than the screen');
    expect(rect.right, lessThanOrEqualTo(screenWidth), reason: 'today is visible without scrolling');
  });

  testWidgets('release years open as decades, newest first with their counts', (tester) async {
    await _pumpProfile(
      tester,
      _StatsAuth(scoreFormat: 'POINT_10_DECIMAL', animeScores: const []),
    );
    await _open(tester, 'Release years');

    final early = tester.getTopLeft(find.text('1990s'));
    final late = tester.getTopLeft(find.text('2020s').last);
    expect(late.dy, lessThan(early.dy));
    expect(find.text('4'), findsOneWidget);
  });

  testWidgets('the bars of a chart grow in when it is first seen, from the top down', (tester) async {
    await _pumpProfile(
      tester,
      _StatsAuth(scoreFormat: 'POINT_10_DECIMAL', animeScores: [
        {'score': 60, 'count': 1},
        {'score': 100, 'count': 2},
      ]),
    );
    double fill(String label) => tester
        .widget<FractionallySizedBox>(find.descendant(
          of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first,
          matching: find.byType(FractionallySizedBox),
        ))
        .widthFactor!;

    await tester.tap(find.text('Scores'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 90));

    expect(fill('10.0'), inExclusiveRange(0, 1), reason: 'the first bar is on its way');
    expect(fill('6.0'), lessThan(fill('10.0')), reason: 'the next one starts a step later');

    await tester.pumpAndSettle();
    expect(fill('10.0'), 1);
    expect(fill('6.0'), 0.5);
  });
}
