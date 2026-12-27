import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';
import '../../screens/character_screen.dart';
import '../../screens/detail_screen.dart';
import '../motion/cover_hero.dart';
import '../motion/pressable.dart';
import '../motion/rounded_hero.dart';
import '../app_image.dart';
import '../media_preview.dart';
import '../people/character_preview.dart';

/// The room between a row of favourites and what comes after it.
const favouritesGap = 16.0;

const _titleGap = 4.0;
const _titleHeight = 1.4;

/// As tall as a card with a picture of [picture] and a title of [fontSize],
/// so its row leaves no empty strip under it.
double _cardHeight(BuildContext context, {required double picture, required double fontSize}) =>
    picture + _titleGap + (MediaQuery.textScalerOf(context).scale(fontSize) * _titleHeight).ceilToDouble();

/// A favourite anime or manga in a profile's horizontal row: shrinks while
/// pressed and its cover flies into the detail page; holding it shows its
/// preview. [heroScope] must be
/// unique on the screen (see `coverHeroTag`).
class FavouriteMediaCard extends StatelessWidget {
  const FavouriteMediaCard({super.key, required this.media, required this.heroScope});

  /// An AniList `Media` object (`{id, title, coverImage}`).
  final Map<String, dynamic> media;
  final String heroScope;

  static const _coverHeight = 140.0;
  static const _titleSize = 11.0;

  /// The height of a row of these.
  static double heightOf(BuildContext context) =>
      _cardHeight(context, picture: _coverHeight, fontSize: _titleSize);

  @override
  Widget build(BuildContext context) {
    final id = media['id'] as int?;
    final image = (media['coverImage'] as Map?)?['large'] as String?;
    final title = context.select<SettingsProvider, String>(
        (settings) => settings.resolveTitle(media['title'] as Map<String, dynamic>?));
    final heroTag = id == null ? null : coverHeroTag(heroScope, id);
    final cover = RoundedHero(
      tag: heroTag,
      borderRadius: BorderRadius.circular(8),
      child: AppImage(url: image, cacheWidth: 200, width: 100, height: _coverHeight),
    );
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Pressable(
        onTap: id == null
            ? null
            : () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DetailScreen(animeId: id, heroTag: heroTag, initialCoverUrl: image),
                  ),
                ),
        onLongPress: id == null ? null : () => showMediaPreview(context, media: media),
        child: SizedBox(
          width: 100,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cover,
              const SizedBox(height: _titleGap),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: _titleSize, height: _titleHeight),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A favourite character in a profile's horizontal row; shrinks while
/// pressed and opens the character's page; holding it shows their preview.
class FavouriteCharacterCard extends StatelessWidget {
  const FavouriteCharacterCard({super.key, required this.character});

  /// An AniList `Character` object (`{id, name, image}`).
  final Map<String, dynamic> character;

  static const _photoSize = 80.0;
  static const _nameSize = 10.0;

  /// The height of a row of these.
  static double heightOf(BuildContext context) => _cardHeight(context, picture: _photoSize, fontSize: _nameSize);

  @override
  Widget build(BuildContext context) {
    final id = character['id'] as int?;
    final image = (character['image'] as Map?)?['medium'] as String?;
    final name = (character['name'] as Map?)?['full'] as String? ?? '';
    final heroTag = id == null ? null : personHeroTag('favourite-characters', id);
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Pressable(
        onTap: id == null
            ? null
            : () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CharacterScreen(characterId: id, name: name, imageUrl: image, heroTag: heroTag),
                  ),
                ),
        onLongPress: id == null ? null : () => showCharacterPreview(context, id: id, name: name, imageUrl: image),
        child: SizedBox(
          width: _photoSize,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: _photoSize,
                height: _photoSize,
                child: RoundedHero(tag: heroTag, child: AppImage(url: image, cacheWidth: 160)),
              ),
              const SizedBox(height: _titleGap),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: _nameSize, height: _titleHeight),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
