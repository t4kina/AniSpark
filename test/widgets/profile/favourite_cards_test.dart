import 'dart:async';
import 'dart:io';

import 'package:anispark/screens/character_screen.dart';
import 'package:anispark/services/anilist_service.dart';
import 'package:anispark/services/api_cache.dart';
import 'package:anispark/services/people_api.dart';
import 'package:anispark/widgets/media_preview.dart';
import 'package:anispark/widgets/people/character_preview.dart';
import 'package:anispark/widgets/profile/favourite_cards.dart';
import 'package:anispark/widgets/skeletons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../helpers/fake_auth_service.dart';
import '../../helpers/memory_cache_store.dart';
import '../../helpers/mock_anilist.dart';
import '../../screens/screen_harness.dart';

const _character = {
  'id': 40,
  'name': {'full': 'Asuna Yuuki'},
  'image': {'medium': null},
};

http.Response _answer() => jsonResponse({
      'data': {
        'Character': {
          'id': 40,
          'isFavourite': false,
          'name': {'full': 'Asuna Yuuki', 'native': 'NATIVE'},
          'image': {'large': null},
          'description': 'A swordswoman. ~!She wins.!~',
          'gender': 'Female',
          'age': '15',
          'media': {
            'edges': [
              {
                'node': {
                  'id': 1,
                  'type': 'ANIME',
                  'title': {'english': 'Sword Art Online'},
                },
              },
            ],
          },
        },
      },
    });

void main() {
  setUpAll(() => HttpOverrides.global = OfflineHttpOverrides());

  Future<void> pumpHeld(WidgetTester tester, Widget child, String text) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(appWith(
      Scaffold(body: Align(alignment: Alignment.topLeft, child: child)),
      cache: ApiCache(MemoryCacheStore()),
    ));
    await tester.longPress(find.text(text));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Widget heldCharacter(PeopleApi api) => Builder(
        builder: (context) => GestureDetector(
          onLongPress: () => showCharacterPreview(context, id: 40, name: 'Asuna Yuuki', api: api),
          child: const Text('held'),
        ),
      );

  testWidgets('holding a favourite anime or manga shows its preview', (tester) async {
    await pumpHeld(
      tester,
      const FavouriteMediaCard(
        media: {
          'id': 1,
          'title': {'english': 'Darling'},
          'coverImage': {'large': null},
        },
        heroScope: 'test',
      ),
      'Darling',
    );

    expect(find.byType(MediaPreview), findsOneWidget);
  });

  testWidgets('holding a favourite character shows its preview', (tester) async {
    await pumpHeld(tester, const FavouriteCharacterCard(character: _character), 'Asuna Yuuki');

    expect(find.byType(CharacterPreview), findsOneWidget);
    expect(find.descendant(of: find.byType(CharacterPreview), matching: find.text('Asuna Yuuki')), findsOneWidget);
  });

  testWidgets('says who the character is, at a size that does not change as it loads', (tester) async {
    final answer = Completer<http.Response>();
    await pumpHeld(
      tester,
      heldCharacter(PeopleApi(service: AniListService(client: MockClient((_) => answer.future)))),
      'held',
    );
    final card = find.descendant(of: find.byType(CharacterPreview), matching: find.byType(Material)).first;
    expect(find.text('Asuna Yuuki'), findsOneWidget, reason: 'the name is known at once');
    expect(find.byType(Skeleton), findsOneWidget);
    final loadingHeight = tester.getSize(card).height;

    answer.complete(_answer());
    await tester.pump();
    await tester.pump();

    expect(find.byType(Skeleton), findsNothing);
    expect(find.text('NATIVE'), findsOneWidget);
    expect(find.text('Female · 15'), findsOneWidget);
    expect(find.text('Sword Art Online'), findsOneWidget);
    expect(find.textContaining('A swordswoman.'), findsOneWidget);
    expect(find.textContaining('She wins'), findsNothing, reason: 'spoilers stay hidden');
    expect(tester.getSize(card).height, loadingHeight);
  });

  testWidgets('open closes the preview and opens the character', (tester) async {
    await pumpHeld(
      tester,
      heldCharacter(PeopleApi(service: AniListService(client: mockAniList([], (_) => _answer())))),
      'held',
    );
    await tester.tap(find.byKey(const ValueKey('preview-open')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(CharacterPreview), findsNothing);
    expect(tester.widget<CharacterScreen>(find.byType(CharacterScreen)).characterId, 40);
  });

  testWidgets('when it fails to load, still shows what was known', (tester) async {
    await pumpHeld(
      tester,
      heldCharacter(PeopleApi(service: AniListService(client: mockAniList([], (_) => jsonResponse({}, status: 404))))),
      'held',
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(Skeleton), findsNothing);
    expect(find.text('Asuna Yuuki'), findsOneWidget);
  });
}
