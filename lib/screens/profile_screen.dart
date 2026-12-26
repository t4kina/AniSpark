import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../widgets/status_bar_scroll_to_top.dart';
import '../widgets/dev_badge.dart';
import '../providers/settings_provider.dart';
import '../services/auth_service.dart';
import '../services/anilist_service.dart';
import '../utils/score_utils.dart';
import '../utils/translations.dart' show tr;
import '../utils/refresh_notifier.dart';
import '../theme/app_motion.dart';
import '../utils/tab_reselect.dart';
import '../widgets/app_refresh_indicator.dart';
import '../widgets/app_sheet.dart';
import '../widgets/motion/arrival_builder.dart';
import '../widgets/motion/fade_switcher.dart';
import '../widgets/profile/favourite_cards.dart';
import '../widgets/profile/profile_card.dart';
import '../widgets/profile/stats_summary.dart';
import '../widgets/sheet_list_surface.dart';
import '../widgets/skeletons.dart';
import '../widgets/load_error_view.dart';
import '../widgets/state_message.dart';
import '../main.dart' show MainNavigation;
import 'settings_screen.dart';
import 'user_profile_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Only reachable signed in: AuthGate shows the login screen instead of
    // the tabs otherwise. Nothing for the frame in which a session ends.
    final signedIn = context.select<AuthService, bool>((auth) => auth.isLoggedIn);
    return signedIn ? const _LoggedInProfile() : const SizedBox.shrink();
  }
}

// ─── Logged In Profile ─────────────────────────────────────────────────────

class _LoggedInProfile extends StatefulWidget {
  const _LoggedInProfile();

  @override
  State<_LoggedInProfile> createState() => _LoggedInProfileState();
}

class _LoggedInProfileState extends State<_LoggedInProfile> {
  // The activity heatmap alone takes up to 6 requests, so stats are only
  // refreshed automatically once they are this old (pull-to-refresh forces).
  static const _statsMaxAge = Duration(minutes: 30);

  /// The profile's index in the bottom navigation.
  static const _profileTab = 4;

  /// Hero scope of the favourite covers.
  static const _favsHeroScope = 'profile-favs';

  final _service = AniListService();
  final _scrollController = ScrollController();
  late final VoidCallback _stopReselectListener;
  int _followersCount = 0;
  int _followingCount = 0;
  List<dynamic> _favoriteAnime = [];
  List<dynamic> _favoriteManga = [];

  /// The header's tab: the favourites follow it (see [_favouritesShown]).
  bool _showManga = false;
  List<dynamic> _favoriteCharacters = [];
  String? _bannerImage;
  bool _statsLoaded = false;
  Map<String, int> _activityDays = {};
  List<dynamic> _following = [];

  /// Loaded with the profile, like [_following], so the followers sheet
  /// opens with its people instead of fetching them and changing height.
  /// Null until known (an older cache did not keep them).
  List<dynamic>? _followers;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthService>();
      final cached = auth.profileExtras;
      if (cached != null) _loadFromCache(cached);
      // Show the cached profile instantly, refreshing it in the background
      // once it is older than [_statsMaxAge] (or was saved without a date).
      final savedAt = cached?['savedAt'] as int?;
      final age = savedAt == null
          ? null
          : DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(savedAt));
      if (age == null || age.isNegative || age > _statsMaxAge) _fetchStats();
    });
    profileRefreshNotifier.addListener(_onRefresh);
    _stopReselectListener = scrollToTopOnReselect(
      tabReselectedNotifier,
      tab: _profileTab,
      onReselected: () => scrollToTop(_scrollController, animate: !AppMotion.reduced(context)),
    );
  }

  /// The preloaded followers, unless they disagree with the count (an
  /// answer AniList refused comes back empty): then the sheet asks again.
  List<dynamic>? get _followersToShow {
    final followers = _followers;
    if (followers == null || (followers.isEmpty && _followersCount > 0)) return null;
    return followers;
  }

  void _loadFromCache(Map<String, dynamic> cached) {
    if (!mounted) return;
    setState(() {
      _bannerImage = cached['bannerImage'] as String?;
      _favoriteAnime = List<dynamic>.from(cached['favoriteAnime'] as List? ?? []);
      _favoriteManga = List<dynamic>.from(cached['favoriteManga'] as List? ?? []);
      _favoriteCharacters = List<dynamic>.from(cached['favoriteCharacters'] as List? ?? []);
      _followersCount = (cached['followersCount'] as num?)?.toInt() ?? 0;
      _followingCount = (cached['followingCount'] as num?)?.toInt() ?? 0;
      _activityDays = (cached['activityDays'] as Map<String, dynamic>? ?? {})
          .map((k, v) => MapEntry(k, (v as num).toInt()));
      _following = List<dynamic>.from(cached['following'] as List? ?? []);
      final followers = cached['followers'] as List?;
      _followers = followers == null ? null : List<dynamic>.from(followers);
      _statsLoaded = true;
    });
  }

  @override
  void dispose() {
    profileRefreshNotifier.removeListener(_onRefresh);
    _stopReselectListener();
    _scrollController.dispose();
    super.dispose();
  }

  void _onRefresh() => _fetchStats();

  Future<void> _fetchStats() async {
    final auth = context.read<AuthService>();
    final userId = auth.user?['id'] as int?;
    if (userId == null || auth.token == null) return;

    // Use banner from auth if available immediately
    if (mounted) {
      setState(() => _bannerImage = auth.user?['bannerImage'] as String?);
    }

    final List<Object> results;
    try {
      results = await Future.wait([
        _service.getUserProfileStats(userId, auth.token!),
        _service.getUserFollowCounts(userId, auth.token!),
        _service.getUserActivityDays(userId, auth.token!),
        _service.getFollowing(userId, auth.token!),
        _service.getFollowers(userId, auth.token!),
      ]);
    } on Exception catch (e) {
      // Keep whatever is already on screen (cached stats) and try next time.
      debugPrint('[ProfileScreen] Loading stats failed: $e');
      return;
    }

    if (!mounted) return;
    final statsResult = results[0] as Map<String, dynamic>;
    final followResult = results[1] as Map<String, int>;
    final activityResult = results[2] as Map<String, int>;
    final followingResult = results[3] as List<dynamic>;
    final followersResult = results[4] as List<dynamic>;

    final user = statsResult['user'] as Map<String, dynamic>?;
    final newBanner = (user?['bannerImage'] as String?) ?? _bannerImage;
    final newFavAnime = (user?['favourites']?['anime']?['nodes'] as List<dynamic>?) ?? [];
    final newFavManga = (user?['favourites']?['manga']?['nodes'] as List<dynamic>?) ?? [];
    final newFavChars = (user?['favourites']?['characters']?['nodes'] as List<dynamic>?) ?? [];
    final newFollowers = followResult['followers'] ?? 0;
    final newFollowing = followResult['following'] ?? 0;

    setState(() {
      _bannerImage = newBanner;
      _favoriteAnime = newFavAnime;
      _favoriteManga = newFavManga;
      _favoriteCharacters = newFavChars;
      _followersCount = newFollowers;
      _followingCount = newFollowing;
      _activityDays = activityResult;
      _following = followingResult;
      _followers = followersResult;
      _statsLoaded = true;
    });

    // Persist so next launch loads instantly without re-fetching
    auth.saveProfileExtras({
      'savedAt': DateTime.now().millisecondsSinceEpoch,
      'bannerImage': newBanner,
      'favoriteAnime': newFavAnime,
      'favoriteManga': newFavManga,
      'favoriteCharacters': newFavChars,
      'followersCount': newFollowers,
      'followingCount': newFollowing,
      'activityDays': activityResult,
      'following': followingResult,
      'followers': followersResult,
    });
  }

  /// The favourite manga on the Manga tab, when there are any; else the
  /// favourite anime, which a tap on Manga then leaves as they are.
  ({bool manga, List<dynamic> list}) get _favouritesShown => _showManga && _favoriteManga.isNotEmpty
      ? (manga: true, list: _favoriteManga)
      : (manga: false, list: _favoriteAnime);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final lang = context.watch<SettingsProvider>().language;
    final user = auth.user;
    if (user == null) {
      return const Scaffold(body: ProfileSkeleton());
    }
    final animeStats =
        user['statistics']?['anime'] as Map<String, dynamic>?;
    final mangaStats =
        user['statistics']?['manga'] as Map<String, dynamic>?;
    final scoreFormat = scoreFormatOf(user);
    final avatar = user['avatar']?['large'] as String?;
    final name = user['name'] as String? ?? tr('feed_unknown', lang);

    return StatusBarScrollToTop(controller: _scrollController, child: Scaffold(
      body: Stack(
        children: [
          AppRefreshIndicator(
        onRefresh: _fetchStats,
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
            // ── Who you are and your stats, on your banner ──────────────
            SliverToBoxAdapter(
              child: ProfileCard(
                name: name,
                lang: lang,
                avatarUrl: avatar,
                bannerUrl: _bannerImage,
                scrollController: _scrollController,
                onMediaChanged: (manga) => setState(() => _showManga = manga),
                animeStats: animeStats,
                mangaStats: mangaStats,
                scoreFormat: scoreFormat,
                onCountTap: (type) => MainNavigation.navigateToTab(type == 'MANGA' ? 1 : 0),
                actions: [
                  ProfileCard.secondaryButton(
                    label: tr('settings', lang),
                    icon: Icons.settings_outlined,
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    ),
                  ),
                ],
                followingCount: _followingCount,
                followersCount: _followersCount,
                onFollowingTap: () => _showFollowSheet(context, tr('following', lang), preloaded: _following),
                onFollowersTap: () => _showFollowSheet(
                  context,
                  tr('followers', lang),
                  preloaded: _followersToShow,
                  expected: _followersCount,
                ),
              ),
            ),

            // ── Favorite Anime ─────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, ProfileCard.followingGap, 16, 10),
                child: Text(tr(_favouritesShown.manga ? 'uprof_favorite_manga' : 'favorite_anime', lang),
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey,
                        letterSpacing: 0.5)),
              ),
            ),
            // The favourites fade in once the stats arrive.
            SliverToBoxAdapter(
              child: FadeSwitcher(
                child: !_statsLoaded
                    ? const SizedBox(key: ValueKey('fav-anime-pending'), height: 170)
                    : _favouritesShown.list.isEmpty
                        ? Container(
                            key: const ValueKey('fav-anime-none'),
                            // Full width, so the message stays left-aligned.
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(tr('no_favourites', lang),
                                style: const TextStyle(color: Colors.grey, fontSize: 13)),
                          )
                        : SizedBox(
                            key: ValueKey(_favouritesShown.manga ? 'fav-manga' : 'fav-anime'),
                            width: double.infinity,
                            height: 170,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: _favouritesShown.list.length,
                              itemBuilder: (_, i) => FavouriteMediaCard(
                                media: _favouritesShown.list[i] as Map<String, dynamic>,
                                heroScope: _favsHeroScope,
                              ),
                            ),
                          ),
              ),
            ),

            // ── Favorite Characters ─────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                child: Text(tr('favorite_characters', lang),
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey,
                        letterSpacing: 0.5)),
              ),
            ),
            SliverToBoxAdapter(
              child: FadeSwitcher(
                child: !_statsLoaded
                    ? const SizedBox(key: ValueKey('fav-chars-pending'), height: 120)
                    : _favoriteCharacters.isEmpty
                        ? Container(
                            key: const ValueKey('fav-chars-none'),
                            // Full width, so the message stays left-aligned.
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(tr('no_favourites', lang),
                                style: const TextStyle(color: Colors.grey, fontSize: 13)),
                          )
                        : SizedBox(
                            key: const ValueKey('fav-chars'),
                            width: double.infinity,
                            height: 120,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: _favoriteCharacters.length,
                              itemBuilder: (_, i) => FavouriteCharacterCard(
                                character: _favoriteCharacters[i] as Map<String, dynamic>,
                              ),
                            ),
                          ),
              ),
            ),

            // ── Statistics: activity, then what the tab's media says ────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
                child: Text(tr('stats_summary', lang),
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey,
                        letterSpacing: 0.5)),
              ),
            ),
            SliverToBoxAdapter(
              child: StatsSummary(
                stats: _showManga ? mangaStats : animeStats,
                manga: _showManga,
                activityDays: _activityDays,
                scoreFormat: scoreFormat,
                lang: lang,
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ),
      ),
        ],
      ),
    ));
  }

  /// [expected] is how many people the sheet will list once it has loaded
  /// them, so it can open at that height; not needed with a [preloaded] list.
  void _showFollowSheet(BuildContext context, String title, {List<dynamic>? preloaded, int expected = 0}) {
    final auth = context.read<AuthService>();
    final userId = auth.user?['id'] as int?;
    showAppSheet<void>(
      context: context,
      maxHeightFraction: _followSheetMaxHeightFraction,
      builder: (_) => _FollowSheet(
        title: title,
        preloaded: preloaded,
        expected: expected,
        userId: userId,
        token: auth.token,
        service: _service,
      ),
    );
  }


}

// ── Follow sheet ──────────────────────────────────────────────────────────────

/// The most of the screen the followers sheet takes; past it the list scrolls.
const _followSheetMaxHeightFraction = 0.7;

class _FollowSheet extends StatefulWidget {
  final String title;
  final List<dynamic>? preloaded;

  /// How many people are about to be loaded, for the placeholder's height.
  final int expected;
  final int? userId;
  final String? token;
  final AniListService service;

  const _FollowSheet({
    required this.title,
    required this.service,
    this.preloaded,
    this.expected = 0,
    this.userId,
    this.token,
  });

  @override
  State<_FollowSheet> createState() => _FollowSheetState();
}

class _FollowSheetState extends State<_FollowSheet> {
  static const _listBottomPadding = 24.0;

  List<dynamic>? _users;
  bool _loading = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    if (widget.preloaded != null) {
      _users = widget.preloaded;
    } else {
      _fetchFollowers();
    }
  }

  Future<void> _fetchFollowers() async {
    if (widget.userId == null || widget.token == null) {
      setState(() => _users = []);
      return;
    }
    setState(() { _loading = true; _hasError = false; });
    try {
      final result = await widget.service.getFollowers(widget.userId!, widget.token!);
      if (mounted) setState(() { _users = result; _loading = false; });
    } on Exception catch (e) {
      debugPrint('[ProfileScreen] Loading followers failed: $e');
      if (mounted) setState(() { _loading = false; _hasError = true; });
    }
  }

  /// Like the other pickers (the Sort sheet): as tall as its people, up to
  /// [_followSheetMaxHeightFraction] of the screen, and a drag scrolls the list
  /// inside it rather than raising the whole sheet.
  @override
  Widget build(BuildContext context) {
    // What loads while the sheet is still sliding up waits for it to
    // arrive: changing height mid-slide shows as a step in the animation.
    return ArrivalBuilder(builder: (context, arrived) => _buildSheet(context, arrived: arrived));
  }

  /// Rows the placeholder shows when nobody is expected: about what "nobody
  /// here" takes, so the sheet barely moves between the two.
  static const _fewRows = 3;

  /// More placeholder rows than this never fit under the sheet's height.
  static const _manyRows = 12;

  Widget _buildSheet(BuildContext context, {required bool arrived}) {
    final lang = context.watch<SettingsProvider>().language;
    final Widget body;
    if (_loading || (!arrived && widget.preloaded == null)) {
      // A row per person on the way, so the sheet opens as tall as it will
      // be and the list replaces the placeholder without moving it.
      body = Flexible(
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: _listBottomPadding),
          child: PeopleSkeleton(
            rows: widget.expected > 0 ? math.min(widget.expected, _manyRows) : _fewRows,
            avatarSize: 44,
            // As tall as a row of the list, the avatar where it will be.
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          ),
        ),
      );
    } else if (_hasError) {
      body = LoadErrorView(onRetry: _fetchFollowers);
    } else if (_users == null || _users!.isEmpty) {
      body = StateMessage(icon: Icons.people_outline_rounded, message: tr('profile_nobody_here', lang));
    } else {
      body = Flexible(
        child: SheetListSurface(
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, _listBottomPadding),
            itemCount: _users!.length,
            itemBuilder: (_, i) => _UserTile(user: _users![i]),
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: AnimatedSize(
        duration: AppMotion.of(context, AppMotion.short),
        curve: AppMotion.standard,
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetTitle(widget.title),
            body,
          ],
        ),
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  final dynamic user;
  const _UserTile({required this.user});

  @override
  Widget build(BuildContext context) {
    final u = user as Map<String, dynamic>;
    final id = u['id'] as int?;
    final name = u['name'] as String? ?? '';
    final avatar = u['avatar']?['large'] as String?;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      leading: CircleAvatar(
        radius: 22,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        backgroundImage: avatar != null ? CachedNetworkImageProvider(avatar) : null,
        child: avatar == null ? const Icon(Icons.person, size: 22) : null,
      ),
      title: BadgedName(name, style: const TextStyle(fontWeight: FontWeight.w500)),
      onTap: id != null
          ? () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => UserProfileScreen(
                    userId: id, name: name, avatarUrl: avatar)))
          : null,
    );
  }
}
