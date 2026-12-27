import 'dart:async';
import 'dart:io';

import 'package:anispark/screens/user_profile_screen.dart';
import 'package:anispark/services/affinity_api.dart';
import 'package:anispark/services/anilist_service.dart';
import 'package:anispark/services/api_cache.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/fake_auth_service.dart';
import '../helpers/memory_cache_store.dart';
import '../helpers/mock_anilist.dart';
import 'screen_harness.dart';

const _viewerId = 1;
const _otherId = 7;

void main() {
  // The affinity card uses the shared client; keep it off the network.
  final offline = OfflineHttpOverrides();
  late ApiCache cache;
  late List<RecordedRequest> log;
  // What AniList holds.
  var following = false;
  // AniList answers without the people (as when it is asked too often).
  var refusePeople = false;

  setUpAll(() => HttpOverrides.global = offline);

  setUp(() {
    cache = ApiCache(MemoryCacheStore());
    log = [];
    following = false;
    refusePeople = false;
    AffinityApi.clearViewerMemo();
  });

  http.Response answer(RecordedRequest request, {required bool isFollower}) {
      if (request.query.contains('ToggleFollow')) {
        following = !following;
        return jsonResponse({
          'data': {
            'ToggleFollow': {'id': _otherId, 'isFollowing': following},
          },
        });
      }
      for (final (list, name) in [('followers', 'Jet'), ('following', 'Ed')]) {
        if (request.query.contains('perPage: 50') && request.query.contains('$list(')) {
          return jsonResponse({
            'data': {
              'Page': {
                list: refusePeople
                    ? null
                    : [
                        {'id': 21, 'name': name, 'avatar': null},
                      ],
              },
            },
          });
        }
      }
      if (request.query.contains('activities')) {
        return jsonResponse({
          'data': {
            'Page': {'activities': []},
          },
        });
      }
      return jsonResponse({
        'data': {
          'User': {'id': _otherId, 'name': 'Faye Valentine', 'isFollowing': following, 'isFollower': isFollower},
          'followersPage': {'pageInfo': {'total': following ? 41 : 40}},
          'followingPage': {'pageInfo': {'total': 12}},
        },
      });
  }

  MockClient aniListClient({required bool isFollower}) =>
      mockAniList(log, (request) => answer(request, isFollower: isFollower));

  AniListService aniList({required bool isFollower}) => AniListService(client: aniListClient(isFollower: isFollower));

  /// Answers like AniList; the profile and the activity wait for
  /// [profileGate] and [activityGate] when given.
  AniListService slowAniList({Future<void>? profileGate, Future<void>? activityGate}) {
    return AniListService(
      client: MockClient((request) async {
        final recorded = RecordedRequest(request);
        await (recorded.query.contains('activities') ? activityGate : profileGate);
        log.add(recorded);
        return answer(recorded, isFollower: false);
      }),
    );
  }

  Future<void> pumpProfile(WidgetTester tester, {int userId = _otherId, bool isFollower = false}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(appWith(
      UserProfileScreen(userId: userId, name: 'faye', service: aniList(isFollower: isFollower)),
      cache: cache,
      auth: FakeAuthService(fakeToken: 'tok', fakeUser: {'id': _viewerId}),
    ));
    // The profile loads from a post-frame callback.
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();
  }

  int toggles() => log.where((request) => request.query.contains('ToggleFollow')).length;

  testWidgets('another user\'s profile offers Follow, which follows them', (tester) async {
    await pumpProfile(tester);
    expect(find.text('Faye Valentine'), findsOneWidget);

    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();

    expect(toggles(), 1);
    expect(following, isTrue);
    expect(find.text('Following'), findsOneWidget);
    expect(find.text('Follow'), findsNothing);
  });

  testWidgets('their follow counts are on the card, and following them counts you in', (tester) async {
    await pumpProfile(tester);
    expect(find.text('12 Following', findRichText: true), findsOneWidget);
    expect(find.text('40 Followers', findRichText: true), findsOneWidget);

    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(find.text('41 Followers', findRichText: true), findsOneWidget);
    expect(find.text('12 Following', findRichText: true), findsOneWidget);

    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unfollow'));
    await tester.pumpAndSettle();
    expect(find.text('40 Followers', findRichText: true), findsOneWidget);
  });

  testWidgets('a tap on their follow counts lists those people, who open their profile', (tester) async {
    await pumpProfile(tester);

    await tester.tap(find.text('40 Followers', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Jet'), findsOneWidget);
    expect(log.last.variables['userId'], _otherId, reason: 'their followers, not the viewer\'s');
    Navigator.pop(tester.element(find.byType(BottomSheet)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('12 Following', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Ed'), findsOneWidget);
    expect(log.last.variables['userId'], _otherId);

    await tester.tap(find.text('Ed'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      tester.widgetList<UserProfileScreen>(find.byType(UserProfileScreen)).map((page) => page.userId),
      contains(21),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('people AniList did not send are an error with a retry, not nobody', (tester) async {
    refusePeople = true;
    await pumpProfile(tester);
    await tester.tap(find.text('40 Followers', findRichText: true));
    await tester.pumpAndSettle();
    // The affinity card, offline, says the same on the page behind.
    Finder inSheet(String text) => find.descendant(of: find.byType(BottomSheet), matching: find.text(text));
    expect(inSheet(loadErrorText), findsOneWidget);
    expect(inSheet('Nobody here yet'), findsNothing);

    refusePeople = false;
    await tester.tap(inSheet('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Jet'), findsOneWidget);
  });

  testWidgets('when following, the button offers Unfollow beside Block and Report', (tester) async {
    following = true;
    await pumpProfile(tester, isFollower: true);
    expect(find.text('Follows You'), findsOneWidget);
    expect(find.bySemanticsLabel('More options'), findsNothing, reason: 'Following already opens the same actions');

    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(find.text('Block'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);

    await tester.tap(find.text('Unfollow'));
    await tester.pumpAndSettle();

    expect(toggles(), 1);
    expect(following, isFalse);
    expect(find.text('Follow'), findsOneWidget);
    expect(find.bySemanticsLabel('More options'), findsOneWidget, reason: 'back once not following');
  });

  testWidgets('the more button offers Block and Report, not Unfollow, when not following', (tester) async {
    await pumpProfile(tester);

    await tester.tap(find.bySemanticsLabel('More options'));
    await tester.pumpAndSettle();

    expect(find.text('Block'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Unfollow'), findsNothing);
  });

  testWidgets('the viewer\'s own profile has no follow actions', (tester) async {
    await pumpProfile(tester, userId: _viewerId);

    expect(find.text('Faye Valentine'), findsOneWidget);
    expect(find.text('Follow'), findsNothing);
    expect(find.bySemanticsLabel('More options'), findsNothing);
  });

  testWidgets('the follow button is there from the start, and acts once AniList has confirmed it', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await cache.write(ApiCache.userKey(_viewerId, 'profile:$_otherId'), {
      'id': _otherId,
      'name': 'Faye Valentine',
      'isFollowing': false,
      'isFollower': false,
    });
    await cache.write(ApiCache.userKey(_viewerId, 'activity:$_otherId'), <dynamic>[]);
    final fresh = Completer<void>();
    await tester.pumpWidget(appWith(
      UserProfileScreen(userId: _otherId, name: 'faye', service: slowAniList(profileGate: fresh.future)),
      cache: cache,
      auth: FakeAuthService(fakeToken: 'tok', fakeUser: {'id': _viewerId}),
    ));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Faye Valentine'), findsOneWidget, reason: 'the cached profile');
    expect(find.text('Follow'), findsOneWidget, reason: 'its room is taken from the first frame');
    await tester.tap(find.text('Follow'));
    await tester.pump();
    expect(toggles(), 0, reason: 'a cached follow state is not trusted');

    fresh.complete();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(toggles(), 1);
  });

  testWidgets('the page arrives with its activity, not before it', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final activity = Completer<void>();
    await tester.pumpWidget(appWith(
      UserProfileScreen(userId: _otherId, name: 'faye', service: slowAniList(activityGate: activity.future)),
      cache: cache,
      auth: FakeAuthService(fakeToken: 'tok', fakeUser: {'id': _viewerId}),
    ));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Faye Valentine'), findsNothing, reason: 'still the placeholder');

    activity.complete();
    await tester.pumpAndSettle();
    expect(find.text('Faye Valentine'), findsOneWidget);
  });
}
