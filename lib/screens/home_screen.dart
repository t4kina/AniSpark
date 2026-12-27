import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../widgets/status_bar_scroll_to_top.dart';
import '../services/anilist_service.dart';
import '../services/api_cache.dart';
import '../services/auth_service.dart';
import '../services/browse_api.dart';
import '../services/discover_api.dart';
import '../providers/settings_provider.dart';
import '../theme/app_motion.dart';
import '../utils/anime_season.dart';
import '../utils/tab_reselect.dart';
import '../utils/translations.dart' show tr, trf;
import '../widgets/app_refresh_indicator.dart';
import '../theme/app_layout.dart';
import '../theme/app_text.dart';
import '../widgets/anime_card.dart';
import '../widgets/app_button.dart';
import '../widgets/home_spotlight.dart';
import '../widgets/media_preview.dart';
import '../widgets/motion/cover_hero.dart';
import '../widgets/motion/fade_switcher.dart';
import '../widgets/motion/pressable.dart';
import '../widgets/motion/rounded_hero.dart';
import '../widgets/skeletons.dart';
import 'browse_screen.dart';
import 'calendar_screen.dart';
import 'detail_screen.dart';
import 'search_screen.dart';
import 'season_screen.dart';
import '../widgets/load_error_view.dart';
import '../widgets/app_image.dart';

/// The bottom-navigation tab that shows Discover.
const _discoverTab = 2;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.discover});

  /// Replaces the AniList discover API, for tests.
  final DiscoverApi? discover;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _service = AniListService();
  late final DiscoverApi _discover = widget.discover ?? DiscoverApi();
  final _scroll = ScrollController();
  late final VoidCallback _stopListeningToReselect;
  List<dynamic> _trending = [];
  List<dynamic> _seasonal = [];
  List<dynamic> _popular = [];
  List<dynamic> _topAiring = [];
  List<dynamic> _trendingManga = [];
  List<dynamic> _topManga = [];
  List<dynamic> _manhwa = [];
  List<dynamic> _weeklySchedule = [];
  bool _loading = true;
  bool _hasError = false;

  static const _sectionMaxAge = Duration(hours: 1);
  static const _scheduleMaxAge = Duration(minutes: 30);

  @override
  void initState() {
    super.initState();
    _stopListeningToReselect = scrollToTopOnReselect(
      tabReselectedNotifier,
      tab: _discoverTab,
      onReselected: _scrollToTop,
    );
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCalendar());
  }

  @override
  void dispose() {
    _stopListeningToReselect();
    _scroll.dispose();
    super.dispose();
  }

  /// Tapping Discover again while it's open goes back to the top.
  void _scrollToTop() {
    if (!mounted) return;
    scrollToTop(_scroll, animate: !AppMotion.reduced(context));
  }

  Future<void> _refresh() async {
    await Future.wait([_load(force: true), _loadCalendar(force: true)]);
  }

  /// THIS WEEK is the calendar's week (same fetch, same cache entry, so
  /// opening either one warms the other) narrowed to what the user is watching.
  Future<void> _loadCalendar({bool force = false}) async {
    final auth = context.read<AuthService>();
    final token = auth.token;
    if (!auth.isLoggedIn || token == null) return;
    final userId = auth.user?['id'] as int?;
    final cache = context.read<ApiCache>();
    void show(List<Map<String, dynamic>> week) {
      if (mounted) setState(() => _weeklySchedule = DiscoverApi.currentlyWatching(week));
    }

    try {
      if (userId == null) {
        // Account id not fetched yet, so there is no cache namespace for it.
        show(await _discover.weekSchedule(token: token));
        return;
      }
      await cache.load<List<Map<String, dynamic>>>(
        key: ApiCache.userKey(userId, DiscoverApi.weekCacheName(DateTime.now())),
        fetch: () => _discover.weekSchedule(token: token),
        decode: DiscoverApi.decodeSchedule,
        onData: (week, {required isFresh}) => show(week),
        maxAge: _scheduleMaxAge,
        force: force,
      );
    } on Exception catch (e) {
      debugPrint('[HomeScreen] Loading the weekly schedule failed: $e');
    }
  }

  bool get _hasAnySection => [
        _trending, _seasonal, _popular, _topAiring,
        _trendingManga, _topManga, _manhwa,
      ].any((items) => items.isNotEmpty);

  /// Shows each section from the cache right away and refreshes it once the
  /// cached copy is older than [_sectionMaxAge] (or always when [force]).
  Future<void> _load({bool force = false}) async {
    setState(() {
      _hasError = false;
      _loading = !_hasAnySection;
    });
    final cache = context.read<ApiCache>();
    // Cache keys use the untranslated season, e.g. `WINTER-2026`.
    final (seasonName, seasonYear) = _currentSeason;
    final (nextSeasonName, nextSeasonYear) = _nextSeason;
    final season = '$seasonName-$seasonYear';
    final nextSeason = '$nextSeasonName-$nextSeasonYear';

    Future<void> section(
      String key,
      Future<List<dynamic>> Function() fetch,
      void Function(List<dynamic> items) apply,
    ) async {
      try {
        await cache.load<List<dynamic>>(
          key: key,
          fetch: fetch,
          decode: (json) => json as List<dynamic>,
          onData: (items, {required isFresh}) {
            if (!mounted) return;
            setState(() {
              apply(items);
              _loading = false;
            });
          },
          maxAge: _sectionMaxAge,
          force: force,
          // The service returns [] on HTTP errors; never let that replace
          // good cached data.
          isValid: (items) => items.isNotEmpty,
        );
      } on Exception catch (e) {
        debugPrint('[HomeScreen] Loading $key failed: $e');
      }
    }

    try {
      await Future.wait([
        section('discover:trending', _service.getTrending,
            (items) => _trending = items),
        section('discover:season:$season', _service.getThisSeason,
            (items) => _seasonal = items),
        section('discover:nextSeason:$nextSeason', _service.getNextSeason,
            (items) => _popular = items),
        section('discover:topAiring', _service.getTopAiring,
            (items) => _topAiring = items),
        section('discover:trendingManga', _service.getTrendingManga,
            (items) => _trendingManga = items),
        section('discover:topManga', _service.getTopManga,
            (items) => _topManga = items),
        section('discover:manhwa', _service.getManhwa,
            (items) => _manhwa = items),
      ]);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _hasError = !_hasAnySection;
        });
      }
    }
  }

  /// AniList season (`WINTER`…`FALL`) and year airing now.
  (String, int) get _currentSeason {
    final month = DateTime.now().month;
    final year = DateTime.now().year;
    String season;
    if (month >= 1 && month <= 3) { season = 'WINTER'; }
    else if (month >= 4 && month <= 6) { season = 'SPRING'; }
    else if (month >= 7 && month <= 9) { season = 'SUMMER'; }
    else { season = 'FALL'; }
    return (season, year);
  }

  (String, int) get _nextSeason {
    final month = DateTime.now().month;
    final year = DateTime.now().year;
    if (month >= 10) return ('WINTER', year + 1);
    if (month >= 7) return ('FALL', year);
    if (month >= 4) return ('SUMMER', year);
    return ('SPRING', year);
  }

  static const _seasonKeys = {
    'WINTER': 'home_season_winter',
    'SPRING': 'home_season_spring',
    'SUMMER': 'home_season_summer',
    'FALL': 'home_season_fall',
  };

  /// Section header [key] filled with the translated [season], e.g.
  /// `CURRENT SEASON - WINTER 2026`.
  String _seasonHeader(String key, (String, int) season, String lang) {
    final (name, year) = season;
    return trf(key, lang, {
      'season': tr(_seasonKeys[name] ?? name, lang),
      'year': year,
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<SettingsProvider>().language;
    return StatusBarScrollToTop(controller: _scroll, child: Scaffold(
      appBar: AppBar(
        title: Text(
          tr('nav_discover', lang),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, AppSpace.md),
            child: Pressable(
              pressedScale: 0.98,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SearchScreen()),
              ),
              child: AbsorbPointer(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: tr('search', lang),
                    prefixIcon:
                        const Icon(Icons.search, size: 20, color: Colors.grey),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: FadeSwitcher(
              child: _loading
                  ? const _HomeSkeleton()
                  : _hasError
                      ? LoadErrorView(onRetry: _load)
                      : _buildSections(lang),
            ),
          ),
        ],
      ),
    ));
  }

  // Each row has its own hero scope: one media can be in several rows, and
  // two covers with one tag on a page break the flight to the detail page.
  Widget _buildSections(String lang) => AppRefreshIndicator(
        onRefresh: _refresh,
        child: SingleChildScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // What is trending most leads the page, on its own banner.
              if (_trending.isNotEmpty && _trending.first is Map<String, dynamic>)
                HomeSpotlight(media: _trending.first as Map<String, dynamic>),
              _buildShortcuts(lang),
              // Less than between the rows below: under a solid button the same
              // room looks bigger than under a title.
              const SizedBox(height: 24),
              if (_weeklySchedule.isNotEmpty) ...[
                _sectionHeader(tr('home_this_week', lang), lang, onSeeAll: _openCalendar),
                const SizedBox(height: 10),
                _buildWeeklySchedule(lang),
                _groupDivider(),
              ],
              _sectionHeader(tr('trending', lang), lang, browse: BrowseQuery.trending, items: _trending),
              const SizedBox(height: 10),
              _buildHorizontalRow(_trending, heroScope: 'home-trending'),
              const SizedBox(height: 20),
              _sectionHeader(_seasonHeader('home_current_season', _currentSeason, lang), lang,
                  onSeeAll: () => _openSeason(_currentSeason)),
              const SizedBox(height: 10),
              _buildHorizontalRow(_seasonal, heroScope: 'home-season'),
              const SizedBox(height: 20),
              _sectionHeader(_seasonHeader('home_upcoming_season', _nextSeason, lang), lang,
                  onSeeAll: () => _openSeason(_nextSeason)),
              const SizedBox(height: 10),
              _buildHorizontalRow(_popular, heroScope: 'home-next-season'),
              const SizedBox(height: 20),
              _sectionHeader(tr('top_airing', lang), lang, browse: BrowseQuery.topAiring, items: _topAiring),
              const SizedBox(height: 10),
              _buildHorizontalRow(_topAiring, heroScope: 'home-top-airing'),
              _groupDivider(above: _groupGap - _rowBottomPadding),
              _sectionHeader(tr('home_trending_manga', lang), lang,
                  browse: BrowseQuery.trendingManga, items: _trendingManga),
              const SizedBox(height: 10),
              _buildHorizontalRow(_trendingManga, heroScope: 'home-trending-manga'),
              const SizedBox(height: 20),
              _sectionHeader(tr('home_top_manga', lang), lang, browse: BrowseQuery.topManga, items: _topManga),
              const SizedBox(height: 10),
              _buildHorizontalRow(_topManga, heroScope: 'home-top-manga'),
              const SizedBox(height: 20),
              _sectionHeader(tr('home_popular_manhwa', lang), lang, browse: BrowseQuery.manhwa, items: _manhwa),
              const SizedBox(height: 10),
              _buildHorizontalRow(_manhwa, heroScope: 'home-manhwa'),
              const SizedBox(height: 24),
            ],
          ),
        ),
      );

  void _openCalendar() => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CalendarScreen()),
      );

  void _openSeason((String, int) season) {
    final (name, year) = season;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SeasonScreen(initial: SeasonYear.tryParse(name, year)),
      ),
    );
  }

  /// "Calendar" and "Seasons" shortcuts at the top of Discover.
  Widget _buildShortcuts(String lang) => Padding(
        // Room to breathe under the spotlight above.
        padding: const EdgeInsets.fromLTRB(16, AppSpace.md, 16, 0),
        child: Row(
          children: [
            Expanded(
              child: AppButton(
                label: tr('cal_shortcut', lang),
                icon: Icons.calendar_month_outlined,
                kind: AppButtonKind.tonal,
                expand: true,
                onPressed: _openCalendar,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                label: tr('season_shortcut', lang),
                icon: Icons.grid_view_outlined,
                kind: AppButtonKind.tonal,
                expand: true,
                onPressed: () => _openSeason(_currentSeason),
              ),
            ),
          ],
        ),
      );

  /// Section title with a "See all" link that runs [onSeeAll], or else
  /// opens the row's [browse] query as a filterable grid, starting with its
  /// [items], when there are any.
  Widget _sectionHeader(String title, String lang,
      {BrowseQuery? browse, List<dynamic> items = const [], VoidCallback? onSeeAll}) {
    final seeAll = onSeeAll ??
        (browse != null && items.isNotEmpty
            ? () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BrowseScreen(title: title, query: browse, initialItems: items),
                  ),
                )
            : null);
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              // The page's own text colour, not grey: these name what the
              // eye is looking for.
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.footnote.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.6),
              ),
            ),
            if (seeAll != null)
              Pressable.dim(
                onTap: seeAll,
                child: Builder(builder: (ctx) {
                  final accent = Theme.of(ctx).colorScheme.primary;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tr('home_see_all', lang),
                        style: AppText.caption.copyWith(color: accent, fontWeight: FontWeight.w600),
                      ),
                      Icon(Icons.chevron_right_rounded, size: 16, color: accent),
                    ],
                  );
                }),
              ),
          ],
        ),
      );
  }

  /// Room between Discover's groups (this week, anime, manga), the same
  /// above and below the line between them.
  static const _groupGap = 24.0;

  /// Space the card rows leave under their cards.
  static const _rowBottomPadding = 12.0;

  /// The line between two groups, in the middle of [_groupGap] on each
  /// side. [above] is less when the content above leaves room of its own.
  Widget _groupDivider({double above = _groupGap}) => Padding(
        padding: EdgeInsets.only(top: above, bottom: _groupGap),
        child: const Divider(height: 1, indent: 16, endIndent: 16),
      );

  Widget _buildHorizontalRow(List<dynamic> items, {required String heroScope}) => SizedBox(
        height: 222,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(left: 16, right: 16, bottom: _rowBottomPadding),
          itemCount: items.length,
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsets.only(right: 10),
            child: SizedBox(
              width: 120,
              child: AnimeCard(animeData: items[i], heroScope: heroScope),
            ),
          ),
        ),
      );

  static const _weekdayKeys = [
    'home_day_mon', 'home_day_tue', 'home_day_wed', 'home_day_thu',
    'home_day_fri', 'home_day_sat', 'home_day_sun',
  ];

  Widget _buildWeeklySchedule(String lang) {
    final settings = context.read<SettingsProvider>();

    return SizedBox(
      height: 130,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(left: 16, right: 8),
        itemCount: _weeklySchedule.length,
        itemBuilder: (ctx, i) {
          final item = _weeklySchedule[i];
          final media = item['media'] as Map<String, dynamic>? ?? {};
          final id = media['id'] as int?;
          final cover = media['coverImage']?['large'] as String?;
          final title = settings.resolveTitle(media['title'] as Map<String, dynamic>?);
          final airingAt = (item['airingAt'] as num?)?.toInt() ?? 0;
          final episode = (item['episode'] as num?)?.toInt() ?? 0;
          final dt = DateTime.fromMillisecondsSinceEpoch(airingAt * 1000);
          final dayLabel = tr(_weekdayKeys[dt.weekday - 1], lang);
          final timeLabel = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
          // A show can air more than once this week, so the scope is per card.
          final heroTag = id == null ? null : coverHeroTag('home-week-$i', id);

          return Pressable(
            onLongPress: id == null ? null : () => showMediaPreview(ctx, media: media),
            onTap: id != null
                ? () => Navigator.push(
                      ctx,
                      MaterialPageRoute(
                        builder: (_) => DetailScreen(animeId: id, heroTag: heroTag, initialCoverUrl: cover),
                      ),
                    )
                : null,
            child: Container(
              width: 220,
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 70,
                    height: 130,
                    child: RoundedHero(
                      tag: heroTag,
                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
                      child: AppImage(url: cover, cacheWidth: 140),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Builder(builder: (c) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Theme.of(c).colorScheme.primary.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '$dayLabel  $timeLabel',
                              style: TextStyle(fontSize: 10, color: Theme.of(c).colorScheme.primary, fontWeight: FontWeight.w600),
                            ),
                          )),
                          const SizedBox(height: 6),
                          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          Text(trf('list_episode_n', lang, {'n': episode}),
                              style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Placeholder shaped like the home page: the two shortcuts, then rows of
/// covers under their titles.
class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  static const _sections = 7;
  static const _coversPerRow = 6;

  @override
  Widget build(BuildContext context) {
    return Skeleton(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The Calendar and Seasons shortcuts, so the rows don't shift
            // down when the content replaces this.
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  Expanded(child: SkeletonBox(height: 40, radius: 20)),
                  SizedBox(width: 10),
                  Expanded(child: SkeletonBox(height: 40, radius: 20)),
                ],
              ),
            ),
            for (var i = 0; i < _sections; i++) const _SectionSkeleton(covers: _coversPerRow),
          ],
        ),
      ),
    );
  }
}

class _SectionSkeleton extends StatelessWidget {
  const _SectionSkeleton({required this.covers});

  final int covers;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 20, 16, 10),
          child: SkeletonBox(width: 120, height: 16, radius: 4),
        ),
        SizedBox(
          height: 210,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: covers,
            itemBuilder: (_, _) => const Padding(
              padding: EdgeInsets.only(right: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 120, height: 170, radius: 8),
                  SizedBox(height: 4),
                  SkeletonBox(width: 100, height: 12),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
