import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_layout.dart';
import '../../utils/translations.dart' show tr, trf;
import '../app_sheet.dart';
import '../motion/pressable.dart';
import 'activity_heatmap.dart';
import 'stats_charts.dart';

/// The profile's statistics as summary cards, after Apple Health's: each
/// says one thing big over a small chart, and a tap opens the full chart.
///
/// Genres, scores and release years are those of [stats], the media of the header's
/// tab; activity is the user's, whatever the tab.
class StatsSummary extends StatelessWidget {
  const StatsSummary({
    super.key,
    required this.stats,
    required this.manga,
    required this.activityDays,
    required this.scoreFormat,
    required this.lang,
    this.today,
  });

  /// AniList's `statistics.anime` or `statistics.manga`.
  final Map<String, dynamic>? stats;

  /// Whether [stats] are the manga ones, for how titles are counted.
  final bool manga;

  /// How many activities each day had, keyed `yyyy-mm-dd`.
  final Map<String, int> activityDays;
  final String? scoreFormat;
  final String lang;

  /// The day the week ends around; now when null.
  final DateTime? today;

  /// The gap between two cards.
  static const gap = AppSpace.md;

  @override
  Widget build(BuildContext context) {
    final countKey = manga ? 'profile_n_manga' : 'profile_n_anime';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ActivityCard(activityDays: activityDays, lang: lang, today: today ?? DateTime.now()),
          const SizedBox(height: gap),
          _GenresCard(genres: genresByCount(stats), countKey: countKey, lang: lang, scoreFormat: scoreFormat),
          const SizedBox(height: gap),
          _ScoresCard(stats: stats, lang: lang, scoreFormat: scoreFormat),
          const SizedBox(height: gap),
          _YearsCard(years: yearCounts(stats?['releaseYears'] as List<dynamic>?), countKey: countKey, lang: lang),
        ],
      ),
    );
  }
}

/// Opens a sheet titled [title] holding [chart].
void _openChart(BuildContext context, String title, Widget chart) {
  showAppSheet<void>(
    context: context,
    builder: (_) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTitle(title),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page, AppSpace.xl),
              child: chart,
            ),
          ),
        ],
      ),
    ),
  );
}

/// A rounded card headed by an accent [icon] and [title], with [child]
/// under it. With [onTap] it shows a chevron and opens on a tap.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;

  /// A note at the end of the heading, like the period shown.
  final String? trailing;
  final VoidCallback? onTap;
  final Widget child;

  static const _radius = BorderRadius.all(Radius.circular(14));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final secondary = context.colors.textSecondary;
    return Semantics(
      button: onTap != null,
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.98,
        child: Container(
          padding: const EdgeInsets.fromLTRB(AppSpace.lg, 14, AppSpace.lg, AppSpace.lg),
          decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: _radius),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon, size: 17, color: scheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(title,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: scheme.primary)),
                  ),
                  if (trailing != null) Text(trailing!, style: TextStyle(fontSize: 13, color: secondary)),
                  if (onTap != null) Icon(Icons.chevron_right_rounded, size: 20, color: secondary),
                ],
              ),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// [value] big, followed by what it counts.
class _BigValue extends StatelessWidget {
  const _BigValue(this.value, this.unit);

  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    // The value takes the width it needs and the unit what is left: as two
    // Flexibles, each would be capped at half the card.
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: math.max(0, constraints.maxWidth - _unitGap)),
            child: Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
          ),
          const SizedBox(width: _unitGap),
          Flexible(
            child: Text(unit,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, color: context.colors.textSecondary)),
          ),
        ],
      ),
    );
  }

  static const _unitGap = 6.0;
}

class _NoData extends StatelessWidget {
  const _NoData(this.lang);

  final String lang;

  @override
  Widget build(BuildContext context) =>
      Text(tr('profile_no_data', lang), style: TextStyle(fontSize: 13, color: context.colors.textSecondary));
}

/// A column per value, as tall as its share of the largest; the largest in
/// the accent, the rest dimmer.
class _MiniColumns extends StatelessWidget {
  const _MiniColumns({required this.values, required this.height, this.width, this.gap = 3, this.highlight});

  final List<int> values;
  final double height;

  /// Each column's width; null shares the row out.
  final double? width;
  final double gap;

  /// The columns drawn in the full accent; the tallest when null.
  final Set<int>? highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxValue = values.fold(0, math.max);
    final top = highlight ?? {values.indexOf(maxValue)};
    return SizedBox(
      height: height,
      child: Row(
        mainAxisSize: width == null ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, value) in values.indexed) ...[
            if (i > 0) SizedBox(width: gap),
            _column(
              height: maxValue == 0 ? 3 : math.max(3, value / maxValue * height),
              color: top.contains(i) ? scheme.primary : scheme.primary.withValues(alpha: 0.35),
            ),
          ],
        ],
      ),
    );
  }

  Widget _column({required double height, required Color color}) {
    final bar = Container(
      height: height,
      width: width,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
    );
    return width == null ? Expanded(child: bar) : bar;
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.activityDays, required this.lang, required this.today});

  final Map<String, int> activityDays;
  final String lang;
  final DateTime today;

  static const _dayKeys = [
    'home_day_mon', 'home_day_tue', 'home_day_wed', 'home_day_thu',
    'home_day_fri', 'home_day_sat', 'home_day_sun',
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final day = DateTime(today.year, today.month, today.day);
    final monday = day.subtract(Duration(days: day.weekday - 1));
    final week = [
      for (var i = 0; i < 7; i++) monday.add(Duration(days: i)),
    ];
    final counts = [for (final d in week) d.isAfter(day) ? 0 : activityDays[ActivityHeatmap.dayKey(d)] ?? 0];
    final active = counts.where((n) => n > 0).length;
    final maxCount = counts.fold(0, math.max);
    const barHeight = 36.0;
    final labelStyle = TextStyle(fontSize: 10, color: context.colors.textSecondary);
    return SummaryCard(
      icon: Icons.calendar_today_rounded,
      title: tr('stats_activity', lang),
      trailing: tr('stats_this_week', lang),
      onTap: () => _openChart(
        context,
        tr('stats_activity', lang),
        ActivityHeatmap(activityDays: activityDays, lang: lang),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: _BigValue('$active', tr(active == 1 ? 'stats_day_active' : 'stats_days_active', lang))),
          const SizedBox(width: AppSpace.lg),
          for (final (i, count) in counts.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 14,
                  height: count == 0 || maxCount == 0 ? 4 : math.max(4, count / maxCount * barHeight),
                  decoration: BoxDecoration(
                    color: count > 0 ? scheme.primary : scheme.onSurface.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 4),
                Text(tr(_dayKeys[i], lang).characters.first, style: labelStyle),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _GenresCard extends StatelessWidget {
  const _GenresCard({required this.genres, required this.countKey, required this.lang, required this.scoreFormat});

  final List<Map<String, dynamic>> genres;
  final String countKey;
  final String lang;
  final String? scoreFormat;

  /// How many genres the bar and its legend split.
  static const _shown = 5;

  /// How many the sheet lists.
  static const _listed = 10;

  @override
  Widget build(BuildContext context) {
    final title = tr('stats_genres', lang);
    if (genres.isEmpty) return SummaryCard(icon: Icons.sell_outlined, title: title, child: _NoData(lang));
    final shown = genres.take(_shown).toList();
    final accent = Theme.of(context).colorScheme.primary;
    // Told apart by lightness, not hue alone: lighter first.
    final palette = [
      Color.lerp(accent, Colors.white, 0.55)!,
      Color.lerp(accent, Colors.white, 0.28)!,
      accent,
      Color.lerp(accent, Colors.black, 0.25)!,
      Color.lerp(accent, Colors.black, 0.48)!,
    ];
    int count(Map<String, dynamic> genre) => (genre['count'] as num?)?.toInt() ?? 0;
    return SummaryCard(
      icon: Icons.sell_outlined,
      title: title,
      onTap: () => _openChart(
        context,
        title,
        GenreBreakdown(
          genres: genres.take(_listed).toList(),
          countKey: countKey,
          lang: lang,
          scoreFormat: scoreFormat,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BigValue(shown.first['genre'] as String? ?? '', trf(countKey, lang, {'n': count(shown.first)})),
          const SizedBox(height: AppSpace.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 10,
              child: Row(
                // The parts have no height of their own.
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, genre) in shown.indexed) ...[
                    if (i > 0) const SizedBox(width: 2),
                    Expanded(flex: math.max(1, count(genre)), child: ColoredBox(color: palette[i])),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpace.md),
          LayoutBuilder(
            builder: (context, constraints) {
              const columnGap = AppSpace.lg;
              final itemWidth = (constraints.maxWidth - columnGap) / 2;
              return Wrap(
                spacing: columnGap,
                runSpacing: 6,
                children: [
                  for (final (i, genre) in shown.indexed)
                    SizedBox(width: itemWidth, child: _legendItem(context, genre, palette[i], count(genre))),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _legendItem(BuildContext context, Map<String, dynamic> genre, Color color, int count) {
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 7),
        Expanded(
          child: Text(genre['genre'] as String? ?? '',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
        ),
        Text('$count', style: TextStyle(fontSize: 13, color: context.colors.textSecondary)),
      ],
    );
  }
}

class _ScoresCard extends StatelessWidget {
  const _ScoresCard({required this.stats, required this.lang, required this.scoreFormat});

  final Map<String, dynamic>? stats;
  final String lang;
  final String? scoreFormat;

  @override
  Widget build(BuildContext context) {
    final title = tr('stats_scores', lang);
    final counts = scoreCounts(stats?['scores'] as List<dynamic>?);
    if (counts.isEmpty) return SummaryCard(icon: Icons.star_outline_rounded, title: title, child: _NoData(lang));
    final mean = (stats?['meanScore'] as num?) ?? 0;
    final mostGiven = topKey(counts);
    final ascending = counts.keys.toList()..sort();
    return SummaryCard(
      icon: Icons.star_outline_rounded,
      title: title,
      onTap: () => _openChart(context, title, ScoreBreakdown(counts: counts, scoreFormat: scoreFormat)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _BigValue(mean > 0 ? statScore(mean, scoreFormat) : '—', tr('stats_mean', lang)),
                const SizedBox(height: 2),
                Text(trf('stats_most_given', lang, {'score': statScore(mostGiven, scoreFormat)}),
                    style: TextStyle(fontSize: 13, color: context.colors.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.lg),
          _MiniColumns(
            values: [for (final score in ascending) counts[score]!],
            highlight: {ascending.indexOf(mostGiven)},
            height: 48,
            width: 9,
          ),
        ],
      ),
    );
  }
}

/// Release years, after Letterboxd's: a thin column for every year, the
/// decade with most titles in the full accent and written big.
class _YearsCard extends StatelessWidget {
  const _YearsCard({required this.years, required this.countKey, required this.lang});

  /// See [yearCounts].
  final Map<int, int> years;
  final String countKey;
  final String lang;

  /// Past this many decades only every other one is labelled.
  static const _maxLabels = 7;

  @override
  Widget build(BuildContext context) {
    final title = tr('stats_release_years', lang);
    if (years.isEmpty) return SummaryCard(icon: Icons.history_rounded, title: title, child: _NoData(lang));
    final decades = decadeCounts(years);
    final top = topKey(decades);
    // From the start of the first decade, so each label sits on its decade.
    final first = decades.keys.reduce(math.min);
    final lastDecade = decades.keys.reduce(math.max);
    final last = years.keys.reduce(math.max);
    final all = [for (var year = first; year <= last; year++) year];
    final gap = all.length > 40 ? 1.0 : 2.0;
    final every = (lastDecade - first) ~/ 10 + 1 > _maxLabels ? 2 : 1;
    bool labelled(int year) => year % 10 == 0 && (lastDecade - year) ~/ 10 % every == 0;
    final labelStyle = TextStyle(fontSize: 11, color: context.colors.textSecondary);
    return SummaryCard(
      icon: Icons.history_rounded,
      title: title,
      onTap: () => _openChart(context, title, DecadeBreakdown(counts: decades, lang: lang)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BigValue(decadeLabel(top, lang), trf(countKey, lang, {'n': decades[top]!})),
          const SizedBox(height: AppSpace.md),
          _MiniColumns(
            values: [for (final year in all) years[year] ?? 0],
            highlight: {
              for (final (i, year) in all.indexed)
                if (year ~/ 10 * 10 == top) i,
            },
            height: 56,
            gap: gap,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final (i, year) in all.indexed) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(
                  child: Text(
                    labelled(year) ? "'${(year % 100).toString().padLeft(2, '0')}" : '',
                    maxLines: 1,
                    overflow: TextOverflow.visible,
                    softWrap: false,
                    style: labelStyle,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
