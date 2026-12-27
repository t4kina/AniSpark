import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';
import '../../screens/character_screen.dart';
import '../../services/api_cache.dart';
import '../../services/auth_service.dart';
import '../../services/people_api.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_layout.dart';
import '../../theme/app_text.dart';
import '../../utils/review_text.dart';
import '../../utils/translations.dart' show tr;
import '../app_button.dart';
import '../app_image.dart';
import '../preview_card.dart';
import 'people_labels.dart';

/// Opens a preview of the character [id] over the page, as holding an anime
/// or a manga does (see `showMediaPreview`): their photo, who they are and a
/// button to open their page. [name] and [imageUrl] show until the rest has
/// loaded.
Future<void> showCharacterPreview(
  BuildContext context, {
  required int id,
  required String name,
  String? imageUrl,
  PeopleApi? api,
}) =>
    showPreview(context, builder: (_) => CharacterPreview(id: id, name: name, imageUrl: imageUrl, api: api));

/// The card [showCharacterPreview] opens.
class CharacterPreview extends StatefulWidget {
  const CharacterPreview({super.key, required this.id, required this.name, this.imageUrl, this.api});

  final int id;
  final String name;
  final String? imageUrl;

  /// Talks to AniList; tests pass one with a mock client.
  final PeopleApi? api;

  @override
  State<CharacterPreview> createState() => _CharacterPreviewState();
}

class _CharacterPreviewState extends State<CharacterPreview> {
  late final PeopleApi _api = widget.api ?? PeopleApi();

  /// What AniList answered; null until then (and for good if it failed).
  CharacterDetail? _loaded;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auth = context.read<AuthService>();
    final cache = context.read<ApiCache>();
    final token = auth.token;
    final viewerId = auth.user?['id'] as int?;
    // The character's page reads and writes the same copy, so opening it
    // from here shows it at once.
    final key = token == null
        ? 'anon:character:${widget.id}'
        : (viewerId == null ? null : ApiCache.userKey(viewerId, 'character:${widget.id}'));
    void show(CharacterDetail character) {
      if (mounted) setState(() => _loaded = character);
    }

    try {
      if (key == null) {
        show(await _api.getCharacter(widget.id, token: token));
      } else {
        await cache.load<CharacterDetail>(
          key: key,
          fetch: () => _api.getCharacter(widget.id, token: token),
          decode: (json) =>
              CharacterDetail.fromJson(json) ?? (throw const FormatException('Not a cached character')),
          onData: (character, {required isFresh}) => show(character),
        );
      }
    } on Exception catch (e) {
      // The card still shows what the page already knew.
      debugPrint('[CharacterPreview] Loading ${widget.id} failed: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open() {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(MaterialPageRoute<void>(
      builder: (_) => CharacterScreen(characterId: widget.id, name: widget.name, imageUrl: widget.imageUrl),
    ));
  }

  Widget _header(BuildContext context, String lang) {
    final settings = context.watch<SettingsProvider>();
    final loaded = _loaded;
    final nativeName = loaded?.nativeName;
    final gender = loaded?.gender;
    final age = loaded?.age;
    final facts = [if (gender != null) genderLabel(gender, lang), ?age].join(' · ');
    // The most popular of what they are in.
    final from = loaded == null || loaded.media.isEmpty ? null : settings.resolveTitle(loaded.media.first.title);
    final soft = AppText.footnote.copyWith(color: context.colors.textSecondary);
    return SizedBox(
      height: PreviewCard.pictureSize.height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox.fromSize(
              size: PreviewCard.pictureSize,
              child: AppImage(
                url: loaded?.imageUrl ?? widget.imageUrl,
                cacheWidth: 300,
                alignment: Alignment.topCenter,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.headline),
                if (nativeName != null) ...[
                  const SizedBox(height: 2),
                  Text(nativeName, maxLines: 1, overflow: TextOverflow.ellipsis, style: soft),
                ],
                if (facts.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(facts, maxLines: 1, overflow: TextOverflow.ellipsis, style: soft),
                ],
                const Spacer(),
                if (from != null)
                  Text(
                    from,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption.copyWith(color: context.colors.textSecondary),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<SettingsProvider>().language;
    return PreviewCard(
      header: _header(context, lang),
      about: cleanReviewText(_loaded?.description, spoilerPlaceholder: tr('review_spoiler', lang)),
      loading: _loading,
      actions: [
        AppButton(
          key: const ValueKey('preview-open'),
          label: tr('preview_open', lang),
          expand: true,
          onPressed: _open,
        ),
      ],
    );
  }
}
