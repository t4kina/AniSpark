import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/score_utils.dart';
import '../../utils/translations.dart' show trf;
import '../motion/drawn_on_sight.dart';

// The numbers behind the profile's statistics, and the full charts its
// summary cards open (see stats_summary.dart).

/// A statistics score (AniList sends them on 0–100) in the user's score
/// format, like every other score in the app.
String statScore(num score, String? format) => formatScore(score / 10, format);

/// The genres in [stats], most titles first.
List<Map<String, dynamic>> genresByCount(Map<String, dynamic>? stats) {
  final raw = (stats?['genres'] as List<dynamic>?) ?? const [];
  return raw.whereType<Map<String, dynamic>>().where((g) => ((g['count'] as num?) ?? 0) > 0).toList()
    ..sort((a, b) => ((b['count'] as num?) ?? 0).compareTo((a['count'] as num?) ?? 0));
}

/// How many titles got each score the user has given. Past a dozen
/// different scores they're grouped by whole point, so a chart stays short.
Map<int, int> scoreCounts(List<dynamic>? raw) {
  final counts = <int, int>{};
  for (final e in (raw ?? const []).whereType<Map<String, dynamic>>()) {
    final score = ((e['score'] as num?) ?? 0).toInt();
    final count = ((e['count'] as num?) ?? 0).toInt();
    if (score > 0 && count > 0) counts[score] = (counts[score] ?? 0) + count;
  }
  if (counts.length <= 12) return counts;
  final grouped = <int, int>{};
  for (final MapEntry(key: score, value: count) in counts.entries) {
    final point = ((score - 1) ~/ 10 + 1) * 10;
    grouped[point] = (grouped[point] ?? 0) + count;
  }
  return grouped;
}

/// How many titles came out in each year.
Map<int, int> yearCounts(List<dynamic>? raw) {
  final years = <int, int>{};
  for (final e in (raw ?? const []).whereType<Map<String, dynamic>>()) {
    final year = ((e['releaseYear'] as num?) ?? 0).toInt();
    final count = ((e['count'] as num?) ?? 0).toInt();
    if (year <= 0 || count <= 0) continue;
    years[year] = (years[year] ?? 0) + count;
  }
  return years;
}

/// [years] (see [yearCounts]) added up by decade, keyed by its first year:
/// 2020 holds 2020–2029.
Map<int, int> decadeCounts(Map<int, int> years) {
  final decades = <int, int>{};
  for (final MapEntry(key: year, value: count) in years.entries) {
    final decade = year ~/ 10 * 10;
    decades[decade] = (decades[decade] ?? 0) + count;
  }
  return decades;
}

/// A decade as text in [lang]: 2020 → "2020s", "Años 2020".
String decadeLabel(int decade, String lang) => trf('stats_decade', lang, {'decade': decade});

/// The key with the highest count; of equals, the largest key.
int topKey(Map<int, int> counts) =>
    counts.entries.reduce((a, b) => b.value > a.value || (b.value == a.value && b.key > a.key) ? b : a).key;

/// A rounded bar filled to [ratio], the accent brightening toward its end.
///
/// It grows to its length the first time it is seen, [order] steps after
/// the first bar of its chart, so a chart fills in from the top down.
class StatBar extends StatelessWidget {
  const StatBar(this.ratio, {super.key, this.order = 0});

  final double ratio;
  final int order;

  /// The wait between one bar of a chart starting to grow and the next.
  static const step = Duration(milliseconds: 50);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        gradient: LinearGradient(colors: [scheme.primary.withValues(alpha: 0.55), scheme.primary]),
      ),
      child: const SizedBox.expand(),
    );
    return Container(
      height: 8,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(4),
      ),
      child: DrawnOnSight(
        delay: step * order,
        builder: (_, drawn) => AnimatedBuilder(
          animation: drawn,
          builder: (_, fill) => FractionallySizedBox(widthFactor: ratio.clamp(0.0, 1.0) * drawn.value, child: fill),
          child: fill,
        ),
      ),
    );
  }
}

/// Each genre with how many titles and the mean score, over a bar as long
/// as its share of the first.
class GenreBreakdown extends StatelessWidget {
  const GenreBreakdown({
    super.key,
    required this.genres,
    required this.countKey,
    required this.lang,
    required this.scoreFormat,
  });

  /// Most titles first (see [genresByCount]); never empty.
  final List<Map<String, dynamic>> genres;

  /// The translation of "{n} titles" for this media type.
  final String countKey;
  final String lang;
  final String? scoreFormat;

  @override
  Widget build(BuildContext context) {
    final maxCount = ((genres.first['count'] as num?) ?? 0).toDouble();
    return Column(
      children: [
        for (final (i, genre) in genres.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
            child: _row(genre, maxCount, order: i),
          ),
      ],
    );
  }

  Widget _row(Map<String, dynamic> genre, double maxCount, {required int order}) {
    final count = (genre['count'] as num?)?.toInt() ?? 0;
    final mean = (genre['meanScore'] as num?) ?? 0;
    var details = trf(countKey, lang, {'n': count});
    if (mean > 0) {
      final score = statScore(mean, scoreFormat);
      details += scoreFormat == 'POINT_3' ? '  ·  $score' : '  ·  $score ★';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(genre['genre'] as String? ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 8),
            Text(details,
                style: const TextStyle(
                    fontSize: 12, color: Colors.grey, fontFeatures: [FontFeature.tabularFigures()])),
          ],
        ),
        const SizedBox(height: 6),
        StatBar(maxCount > 0 ? count / maxCount : 0, order: order),
      ],
    );
  }
}

/// One row per score, highest first: the score in the user's format, a bar
/// as long as how often they gave it, and the count.
class ScoreBreakdown extends StatelessWidget {
  const ScoreBreakdown({super.key, required this.counts, required this.scoreFormat});

  /// See [scoreCounts]; never empty.
  final Map<int, int> counts;
  final String? scoreFormat;

  @override
  Widget build(BuildContext context) {
    final rows = counts.entries.toList()..sort((a, b) => b.key.compareTo(a.key));
    final maxCount = rows.map((e) => e.value).reduce(math.max);
    return Column(
      children: [
        for (final (i, row) in rows.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
            child: CountBarRow(
              label: statScore(row.key, scoreFormat),
              labelWidth: 40,
              ratio: row.value / maxCount,
              count: row.value,
              order: i,
            ),
          ),
      ],
    );
  }
}

/// One row per decade, newest first: what the user watches now leads.
class DecadeBreakdown extends StatelessWidget {
  const DecadeBreakdown({super.key, required this.counts, required this.lang});

  /// See [decadeCounts]; never empty.
  final Map<int, int> counts;
  final String lang;

  @override
  Widget build(BuildContext context) {
    final rows = counts.entries.toList()..sort((a, b) => b.key.compareTo(a.key));
    final maxCount = rows.map((e) => e.value).reduce(math.max);
    return Column(
      children: [
        for (final (i, row) in rows.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
            child: CountBarRow(
              label: decadeLabel(row.key, lang),
              labelWidth: 84,
              ratio: row.value / maxCount,
              count: row.value,
              order: i,
            ),
          ),
      ],
    );
  }
}

/// [label], a bar filled to [ratio] and [count] at its end.
class CountBarRow extends StatelessWidget {
  const CountBarRow({
    super.key,
    required this.label,
    required this.labelWidth,
    required this.ratio,
    required this.count,
    required this.order,
  });

  final String label;
  final double labelWidth;
  final double ratio;
  final int count;
  final int order;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 12, color: Colors.grey, fontFeatures: [FontFeature.tabularFigures()]);
    return Row(
      children: [
        SizedBox(width: labelWidth, child: Text(label, maxLines: 1, style: style)),
        const SizedBox(width: 8),
        Expanded(child: StatBar(ratio, order: order)),
        const SizedBox(width: 8),
        SizedBox(
          width: 32,
          child: Text('$count', textAlign: TextAlign.end, style: style.copyWith(fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}
