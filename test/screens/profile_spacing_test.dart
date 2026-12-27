import 'dart:io';

import 'package:anispark/screens/profile_screen.dart';
import 'package:anispark/screens/user_profile_screen.dart';
import 'package:anispark/services/affinity_api.dart';
import 'package:anispark/services/api_cache.dart';
import 'package:anispark/utils/affinity.dart';
import 'package:anispark/utils/translations.dart';
import 'package:anispark/widgets/profile/favourite_cards.dart';
import 'package:anispark/widgets/profile/stats_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_auth_service.dart';
import '../helpers/memory_cache_store.dart';
import 'screen_harness.dart';

final _media = {
  'id': 100,
  'title': {'romaji': 'ONE PIECE', 'english': 'ONE PIECE'},
  'coverImage': {'large': null},
};
final _character = {
  'id': 200,
  'name': {'full': 'Nami'},
  'image': {'medium': null},
};

class _Auth extends FakeAuthService {
  _Auth() : super(fakeToken: 'tok', fakeUser: {'id': 1, 'name': 'Spike'});

  @override
  Map<String, dynamic>? get profileExtras => {
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'favoriteAnime': [_media],
        'favoriteCharacters': [_character],
      };
}

/// The gap everything after a row of favourites keeps, from the title under
/// the pictures: no empty strip in the row adds to it.
void main() {
  late ApiCache cache;

  setUpAll(() => HttpOverrides.global = OfflineHttpOverrides());

  setUp(() {
    cache = ApiCache(MemoryCacheStore());
    AffinityApi.clearViewerMemo();
  });

  Future<void> pump(WidgetTester tester, Widget screen, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(393, 2400);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(appWith(screen, cache: cache, auth: _Auth()));
    await tester.pump();
    await tester.pumpAndSettle();
  }

  Future<void> cacheFriend({required bool characters, required bool affinity}) async {
    await cache.write(ApiCache.userKey(1, 'profile:7'), {
      'id': 7,
      'name': 'Faye',
      'favourites': {
        'anime': {
          'nodes': [_media],
        },
        'characters': {
          'nodes': [if (characters) _character],
        },
      },
    });
    await cache.write(ApiCache.userKey(1, 'activity:7'), [
      {'id': 1, 'type': 'TEXT', 'text': 'Jackpot!', 'createdAt': DateTime.now().millisecondsSinceEpoch ~/ 1000 - 60},
    ]);
    final entries = [for (var i = 1; i <= 12; i++) AffinityEntry(mediaId: i, score: i * 8.0, title: {'english': 'S$i'})];
    await cache.write(
        ApiCache.userKey(1, 'affinity:7:ANIME'), affinity ? sharedTitles(entries, entries) : <SharedTitle>[]);
    await cache.write(ApiCache.userKey(1, 'affinity:7:MANGA'), <SharedTitle>[]);
  }

  double bottomOf(WidgetTester tester, String text) => tester.getBottomLeft(find.text(text)).dy;
  double topOf(WidgetTester tester, String key) => tester.getTopLeft(find.text(tr(key, 'English'))).dy;
  Matcher gap() => closeTo(favouritesGap, 1);

  testWidgets("one's own favourites, characters and stats", (tester) async {
    await pump(tester, const ProfileScreen());
    expect(topOf(tester, 'favorite_characters') - bottomOf(tester, 'ONE PIECE'), gap());
    expect(tester.getTopLeft(find.byType(StatsSummary)).dy - bottomOf(tester, 'Nami'), gap());
  });

  testWidgets("a friend's favourites, then their recent activity", (tester) async {
    await cacheFriend(characters: false, affinity: false);
    await pump(tester, const UserProfileScreen(userId: 7, name: 'Faye'));
    expect(topOf(tester, 'uprof_recent_activity') - bottomOf(tester, 'ONE PIECE'), gap());
  });

  testWidgets("a friend's favourites, the affinity and their recent activity", (tester) async {
    await cacheFriend(characters: false, affinity: true);
    await pump(tester, const UserProfileScreen(userId: 7, name: 'Faye'));
    final card = tester.getRect(
        find.ancestor(of: find.text(tr('affinity_title', 'English')), matching: find.byType(Container)).first);
    expect(card.top - bottomOf(tester, 'ONE PIECE'), gap());
    expect(topOf(tester, 'uprof_recent_activity') - card.bottom, gap());
  });

  testWidgets("a friend's characters, then their recent activity", (tester) async {
    await cacheFriend(characters: true, affinity: false);
    await pump(tester, const UserProfileScreen(userId: 7, name: 'Faye'));
    expect(topOf(tester, 'favorite_characters') - bottomOf(tester, 'ONE PIECE'), gap());
    expect(topOf(tester, 'uprof_recent_activity') - bottomOf(tester, 'Nami'), gap());
  });

  testWidgets('with large text the rows grow and nothing is cut off', (tester) async {
    await cacheFriend(characters: true, affinity: false);
    await pump(tester, const UserProfileScreen(userId: 7, name: 'Faye'), textScale: 2);
    expect(tester.takeException(), isNull);
    expect(topOf(tester, 'favorite_characters') - bottomOf(tester, 'ONE PIECE'), gap());
  });
}
