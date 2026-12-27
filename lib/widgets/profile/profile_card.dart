import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';
import '../../utils/score_utils.dart';
import '../../utils/translations.dart' show tr, trf;
import '../blurred_backdrop.dart';
import '../dev_badge.dart';
import '../genre_filter_sheet.dart' show genreLabel;
import '../motion/fade_switcher.dart';
import '../motion/pressable.dart';
import '../motion/rounded_hero.dart';
import 'avatar_viewer.dart';
import 'count_up_text.dart';
import '../app_image.dart';

/// The top of a profile, own or a friend's, laid out like a profile on X:
/// a thin banner from the very top of the screen, the avatar sitting on its
/// lower edge, the profile's buttons at the right under the banner, then
/// the name, a line of who they are, their follows and stats as plain text,
/// and Anime / Manga tabs. Flat on the page: no veil, no glass.
class ProfileCard extends StatefulWidget {
  const ProfileCard({
    super.key,
    required this.name,
    required this.lang,
    this.avatarUrl,
    this.avatarHeroTag,
    this.bannerUrl,
    this.animeStats,
    this.mangaStats,
    this.scoreFormat,
    this.nameTag,
    this.actions = const [],
    this.actionsTop = 10,
    this.followingCount,
    this.followersCount,
    this.onFollowingTap,
    this.onFollowersTap,
    this.onCountTap,
    this.onMediaChanged,
    this.scrollController,
  });

  final String name;
  final String lang;
  final String? avatarUrl;

  /// Tag of the avatar that was tapped to open this profile (see
  /// `personHeroTag`), so it flies to the one here.
  final String? avatarHeroTag;
  final String? bannerUrl;

  /// AniList `statistics.anime` / `statistics.manga` (scores on 0–100).
  final Map<String, dynamic>? animeStats;
  final Map<String, dynamic>? mangaStats;

  /// The viewer's score format, for the means.
  final String? scoreFormat;

  /// Shown beside the name, e.g. "Follows you".
  final String? nameTag;

  /// The buttons at the right under the banner, in order: see
  /// [ProfileCard.primaryButton], [ProfileCard.secondaryButton] and
  /// [ProfileCard.roundButton].
  final List<Widget> actions;

  /// The gap between the banner and [actions].
  final double actionsTop;

  /// The follow counts, as a line of text; the line is left out without
  /// either.
  final int? followingCount;
  final int? followersCount;
  final VoidCallback? onFollowingTap;
  final VoidCallback? onFollowersTap;

  /// Tapping "N anime" / "N manga" under the name, with `ANIME` or `MANGA`.
  final ValueChanged<String>? onCountTap;

  /// Told when the Anime / Manga tab changes, with true for Manga, so the
  /// page can follow it (its favourites, say).
  final ValueChanged<bool>? onMediaChanged;

  /// The scroll view the card heads. Pulled down past its top, the banner
  /// stretches up to fill the room instead of leaving a gap above it.
  final ScrollController? scrollController;

  /// The avatar's diameter.
  static const avatarSize = 78.0;

  /// The banner's height: about a third of the width, as on X, and always
  /// room below the status bar for a back button.
  static double bannerHeight(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final top = MediaQuery.paddingOf(context).top;
    return math.max(width / 3, top + 88);
  }

  /// Where the name is on the page.
  static double nameTop(BuildContext context) => bannerHeight(context) + _nameTop;

  /// Where the avatar is on the page, for a placeholder that shows it
  /// before the header is there.
  static Rect avatarRect(BuildContext context) => Rect.fromLTWH(
        _avatarLeft + _avatarRing,
        bannerHeight(context) - _avatarOverlap + _avatarRing,
        avatarSize,
        avatarSize,
      );

  /// A round outlined icon button, e.g. more. [tooltip] names it for
  /// screen readers.
  static Widget roundButton({required IconData icon, required String tooltip, required VoidCallback onPressed}) =>
      _RoundButton(icon: icon, tooltip: tooltip, onPressed: onPressed);

  /// The filled pill, for what the profile is mostly for (Follow).
  static Widget primaryButton({required String label, IconData? icon, Widget? trailing, VoidCallback? onPressed}) =>
      _PillButton(label: label, icon: icon, trailing: trailing, onPressed: onPressed, filled: true);

  /// An outlined pill (Settings, Following).
  static Widget secondaryButton({required String label, IconData? icon, Widget? trailing, VoidCallback? onPressed}) =>
      _PillButton(label: label, icon: icon, trailing: trailing, onPressed: onPressed, filled: false);

  /// The room above whatever the page shows right after the card.
  static const followingGap = 24.0;

  @override
  State<ProfileCard> createState() => _ProfileCardState();
}

const _side = 16.0;
const _avatarRing = 4.0;
const _avatarLeft = _side - _avatarRing;

/// How far the avatar reaches up into the banner.
const _avatarOverlap = 40.0;

/// The buttons' height.
const _actionHeight = 36.0;

/// The gap between the banner and the name, which is just below the avatar.
const _nameTop = 50.0;

class _ProfileCardState extends State<ProfileCard> {
  bool _manga = false;

  /// How far the page is pulled down past its top (see
  /// [ProfileCard.scrollController]).
  final _stretch = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    widget.scrollController?.addListener(_followScroll);
  }

  @override
  void didUpdateWidget(ProfileCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController?.removeListener(_followScroll);
      widget.scrollController?.addListener(_followScroll);
    }
  }

  @override
  void dispose() {
    widget.scrollController?.removeListener(_followScroll);
    _stretch.dispose();
    super.dispose();
  }

  void _followScroll() {
    final scroll = widget.scrollController;
    if (scroll == null || scroll.positions.length != 1) return;
    final pixels = scroll.position.pixels;
    _stretch.value = pixels < 0 ? -pixels : 0;
  }

  /// Flies the avatar into the viewer when the page was not opened from one.
  final _viewerTag = Object();

  /// The genre the person has the most anime (else manga) in.
  String? get _topGenre {
    for (final stats in [widget.animeStats, widget.mangaStats]) {
      final genres = (stats?['genres'] as List<dynamic>?)?.whereType<Map<String, dynamic>>().toList() ?? [];
      if (genres.isEmpty) continue;
      genres.sort((a, b) => ((b['count'] as num?) ?? 0).compareTo((a['count'] as num?) ?? 0));
      final genre = genres.first['genre'] as String?;
      if (genre != null && genre.isNotEmpty) return genre;
    }
    return null;
  }

  static int _int(Map<String, dynamic>? stats, String key) => (stats?[key] as num?)?.toInt() ?? 0;

  String _mean(Map<String, dynamic>? stats) {
    final mean = (stats?['meanScore'] as num?) ?? 0;
    return mean > 0 ? formatScore(mean / 10, widget.scoreFormat) : '—';
  }

  @override
  Widget build(BuildContext context) {
    final banner = ProfileCard.bannerHeight(context);
    return ClipRect(
      clipper: _StretchClipper(_stretch),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Pulled down past the top, the banner reaches up to fill the room.
          ValueListenableBuilder<double>(
            valueListenable: _stretch,
            builder: (context, stretch, child) =>
                Positioned(left: 0, right: 0, top: -stretch, height: banner + stretch, child: child!),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _background(context),
                // Only enough shade at the very top for the status bar.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.center,
                      colors: [Colors.black.withValues(alpha: 0.32), Colors.black.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: banner),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _side),
                child: _nameAndActions(context),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(_side, 4, _side, 0),
                child: _details(context),
              ),
              const SizedBox(height: 6),
              _tabs(context),
            ],
          ),
          Positioned(left: _avatarLeft, top: banner - _avatarOverlap, child: _avatar(context)),
        ],
      ),
    );
  }

  Widget _background(BuildContext context) {
    final banner = widget.bannerUrl;
    if (banner == null || banner.isEmpty) return _noBanner(context);
    return AppImage(url: banner, cacheWidth: 900, error: _noBanner(context));
  }

  /// Without a banner: the avatar, blurred into colour (as the app's other
  /// headers do), else the accent.
  Widget _noBanner(BuildContext context) {
    final avatar = widget.avatarUrl;
    if (avatar != null && avatar.isNotEmpty) return BlurredBackdrop(url: avatar);
    return ColoredBox(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.55));
  }

  /// Ringed in the page's colour, so it sits cut out of the banner. Tapped,
  /// the picture opens large (see [showAvatarViewer]).
  Widget _avatar(BuildContext context) {
    final avatar = widget.avatarUrl;
    final heroTag = widget.avatarHeroTag ?? _viewerTag;
    final ringed = Container(
      padding: const EdgeInsets.all(_avatarRing),
      decoration: BoxDecoration(shape: BoxShape.circle, color: Theme.of(context).scaffoldBackgroundColor),
      child: RoundedHero(
        tag: heroTag,
        borderRadius: BorderRadius.circular(ProfileCard.avatarSize / 2),
        child: CircleAvatar(
          radius: ProfileCard.avatarSize / 2,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          backgroundImage: avatar == null ? null : CachedNetworkImageProvider(avatar),
          child: avatar == null ? Icon(Icons.person, size: 38, color: context.colors.textSecondary) : null,
        ),
      ),
    );
    if (avatar == null || avatar.isEmpty) return ringed;
    return Semantics(
      button: true,
      label: tr('profile_picture', widget.lang),
      child: Pressable(
        onTap: () => showAvatarViewer(context, url: avatar, heroTag: heroTag),
        child: ringed,
      ),
    );
  }

  /// The buttons at the right and the name under the avatar. Buttons low
  /// enough to reach the name's line have it beside them, never under.
  Widget _nameAndActions(BuildContext context) {
    final actions = SizedBox(
      height: _actionHeight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, action) in widget.actions.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            action,
          ],
        ],
      ),
    );
    final roomToName = _nameTop - widget.actionsTop - _actionHeight;
    if (roomToName >= 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: widget.actionsTop),
          Align(alignment: Alignment.centerRight, child: actions),
          SizedBox(height: roomToName),
          _name(context),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: _nameTop),
            // A long name shrinks to the room the buttons leave.
            child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: _name(context)),
          ),
        ),
        const SizedBox(width: 12),
        Padding(padding: EdgeInsets.only(top: widget.actionsTop), child: actions),
      ],
    );
  }

  /// No @handle: on AniList it would only be the name again.
  Widget _name(BuildContext context) => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          BadgedName(
            widget.name,
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface),
          ),
          if (widget.nameTag != null)
            DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Text(widget.nameTag!, style: TextStyle(fontSize: 12, color: context.colors.textSecondary)),
              ),
            ),
        ],
      );

  /// A line of who they are, the follows and the stats.
  Widget _details(BuildContext context) {
    final lang = widget.lang;
    final ink = Theme.of(context).colorScheme.onSurface;
    final soft = context.colors.textSecondary;
    final genre = _topGenre;
    final softStyle = TextStyle(fontSize: 15, color: soft);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            if (genre != null)
              _meta(Icons.auto_awesome_outlined, trf('profile_genre_fan', lang, {'genre': genreLabel(genre, lang)}),
                  softStyle),
            _countsMeta(softStyle),
          ],
        ),
        if (widget.followingCount != null || widget.followersCount != null) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 18,
            runSpacing: 4,
            children: [
              if (widget.followingCount case final n?)
                _inlineCount(n, tr('following', lang), widget.onFollowingTap, ink, soft),
              if (widget.followersCount case final n?)
                _inlineCount(n, tr('followers', lang), widget.onFollowersTap, ink, soft),
            ],
          ),
        ],
        const SizedBox(height: 16),
        FadeSwitcher(
          child: KeyedSubtree(
            key: ValueKey(_manga),
            child: _statsLine(ink, soft),
          ),
        ),
      ],
    );
  }

  Widget _meta(IconData icon, String text, TextStyle style) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: style.color),
          const SizedBox(width: 4),
          Flexible(child: Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      );

  /// "N anime · N manga", each tappable when [ProfileCard.onCountTap] is set.
  Widget _countsMeta(TextStyle style) {
    final lang = widget.lang;
    Widget count(String type, String text) => widget.onCountTap == null
        ? Text(text, style: style)
        : Semantics(
            button: true,
            child: Pressable.dim(onTap: () => widget.onCountTap!(type), child: Text(text, style: style)),
          );
    // Wraps rather than overflow on a narrow phone or with large text.
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Icon(Icons.live_tv_outlined, size: 16, color: style.color),
        const SizedBox(width: 4),
        count('ANIME', trf('profile_n_anime', lang, {'n': _int(widget.animeStats, 'count')})),
        Text(' · ', style: style),
        count('MANGA', trf('profile_n_manga', lang, {'n': _int(widget.mangaStats, 'count')})),
      ],
    );
  }

  Widget _inlineCount(int n, String label, VoidCallback? onTap, Color ink, Color soft) {
    final text = Text.rich(TextSpan(children: [
      TextSpan(text: '$n', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ink)),
      TextSpan(text: ' $label', style: TextStyle(fontSize: 15, color: soft)),
    ]));
    if (onTap == null) return text;
    return Semantics(button: true, child: Pressable.dim(onTap: onTap, child: text));
  }

  /// The stats of the open tab in three equal columns, value over label.
  /// Each stat keeps its slot whatever its number, so switching Anime and
  /// Manga changes what is written and moves nothing; a long number shrinks
  /// to fit its column rather than push the others.
  Widget _statsLine(Color ink, Color soft) {
    final lang = widget.lang;
    final stats = _manga ? widget.mangaStats : widget.animeStats;
    final valueStyle = TextStyle(fontSize: 17, height: 1.2, fontWeight: FontWeight.w700, color: ink);
    final labelStyle = TextStyle(fontSize: 13, height: 1.2, color: soft);
    final items = _manga
        ? [
            (Text(_mean(stats), style: valueStyle), tr('profile_stat_mean', lang)),
            (CountUpText(_int(stats, 'chaptersRead'), style: valueStyle), tr('profile_chapters', lang)),
            (CountUpText(_int(stats, 'volumesRead'), style: valueStyle), tr('profile_stat_volumes', lang)),
          ]
        : [
            (Text(_mean(stats), style: valueStyle), tr('profile_stat_mean', lang)),
            (CountUpText(_int(stats, 'episodesWatched'), style: valueStyle), tr('profile_episodes', lang)),
            (
              CountUpText(_int(stats, 'minutesWatched') / 1440, fractionDigits: 1, style: valueStyle),
              tr('profile_stat_days', lang),
            ),
          ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (value, label)) in items.indexed)
          Expanded(
            key: ValueKey('profile-stat-$i'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: value),
                const SizedBox(height: 2),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle),
              ],
            ),
          ),
      ],
    );
  }

  /// Anime / Manga, edge to edge, the open one underlined in the accent.
  Widget _tabs(BuildContext context) {
    final lang = widget.lang;
    final scheme = Theme.of(context).colorScheme;
    Widget tab(String label, bool manga) {
      final selected = _manga == manga;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_manga == manga) return;
              setState(() => _manga = manga);
              widget.onMediaChanged?.call(manga);
            },
            child: SizedBox(
              height: 46,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: AppMotion.of(context, AppMotion.short),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? scheme.onSurface : context.colors.textSecondary,
                    ),
                    child: Text(label),
                  ),
                  Positioned(
                    bottom: 0,
                    child: AnimatedOpacity(
                      duration: AppMotion.of(context, AppMotion.short),
                      opacity: selected ? 1 : 0,
                      child: Container(
                        width: 56,
                        height: 4,
                        decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor))),
      child: Row(children: [tab(tr('nav_anime', lang), false), tab(tr('nav_manga', lang), true)]),
    );
  }
}

/// An outlined pill, or filled in the page's ink for the main action.
class _PillButton extends StatelessWidget {
  const _PillButton({required this.label, required this.filled, this.icon, this.trailing, this.onPressed});

  final String label;
  final bool filled;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final page = Theme.of(context).scaffoldBackgroundColor;
    final foreground = filled ? page : scheme.onSurface;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: Pressable(
        onTap: onPressed,
        child: Container(
          height: _actionHeight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: filled ? scheme.onSurface : Colors.transparent,
            borderRadius: BorderRadius.circular(_actionHeight / 2),
            border: filled ? null : Border.all(color: scheme.outline),
          ),
          child: IconTheme.merge(
            data: IconThemeData(color: foreground, size: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon), const SizedBox(width: 6)],
                Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: foreground)),
                if (trailing != null) ...[const SizedBox(width: 2), trailing!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: tooltip,
      child: Pressable(
        onTap: onPressed,
        child: Container(
          width: _actionHeight,
          height: _actionHeight,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: scheme.outline)),
          child: Icon(icon, size: 18, color: scheme.onSurface),
        ),
      ),
    );
  }
}

/// Clips to the card, but for the room above it while the page is pulled
/// down past its top, which the stretched banner fills.
class _StretchClipper extends CustomClipper<Rect> {
  _StretchClipper(this.stretch) : super(reclip: stretch);

  final ValueListenable<double> stretch;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, -stretch.value, size.width, size.height);

  @override
  bool shouldReclip(_StretchClipper oldClipper) => oldClipper.stretch != stretch;
}
