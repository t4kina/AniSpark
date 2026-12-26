import 'package:flutter/material.dart';

import '../../utils/translations.dart' show tr, trf;
import '../motion/drawn_on_sight.dart';

/// A year of activity, a square per day, oldest left and today right: the
/// more the user did that day, the stronger its accent. A tap on a day says
/// what happened then.
class ActivityHeatmap extends StatelessWidget {
  const ActivityHeatmap({super.key, required this.activityDays, required this.lang});

  /// How many activities each day had, keyed `yyyy-mm-dd`.
  final Map<String, int> activityDays;
  final String lang;

  static const _cellSize = 13.0;
  static const _gap = 3.0;
  static const _step = _cellSize + _gap;
  static const _sweep = Duration(milliseconds: 900);

  /// A day as text, e.g. "Jan 5, 2025" in English.
  static String _date(DateTime day, String lang) => trf('profile_date', lang, {
        'month': tr(_monthKeys[day.month - 1], lang),
        'day': day.day,
        'year': day.year,
      });

  static const _monthKeys = [
    'profile_month_jan', 'profile_month_feb', 'profile_month_mar',
    'profile_month_apr', 'profile_month_may', 'profile_month_jun',
    'profile_month_jul', 'profile_month_aug', 'profile_month_sep',
    'profile_month_oct', 'profile_month_nov', 'profile_month_dec',
  ];

  /// [day]'s key in [activityDays].
  static String dayKey(DateTime day) =>
      '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    // 52 weeks, starting on the Monday of the week a year ago.
    final today = DateTime.now();
    final startRaw = today.subtract(const Duration(days: 364));
    final startDay = startRaw.subtract(Duration(days: startRaw.weekday - 1));
    final totalWeeks = ((today.difference(startDay).inDays + 1) / 7).ceil();
    final maxCount = activityDays.values.fold(0, (a, b) => a > b ? a : b);

    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final levels = [
      scheme.onSurface.withValues(alpha: 0.08),
      accent.withValues(alpha: 0.25),
      accent.withValues(alpha: 0.50),
      accent.withValues(alpha: 0.75),
      accent,
    ];
    Color cellColor(int count) {
      if (count == 0) return levels[0];
      if (maxCount == 0) return accent;
      final ratio = count / maxCount;
      if (ratio < 0.25) return levels[1];
      if (ratio < 0.50) return levels[2];
      if (ratio < 0.75) return levels[3];
      return levels[4];
    }

    String? tooltip;
    const legendStyle = TextStyle(fontSize: 10, color: Colors.grey);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The weeks appear in a sweep, latest first, when the map is seen.
        DrawnOnSight(
          duration: _sweep,
          builder: (ctx, drawn) => StatefulBuilder(
            builder: (ctx, setLocal) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  // Opens on the latest weeks; older ones are a swipe left.
                  reverse: true,
                  child: GestureDetector(
                    onTapUp: (details) {
                      final week = (details.localPosition.dx / _step).floor();
                      final dow = (details.localPosition.dy / _step).floor();
                      if (week < 0 || week >= totalWeeks || dow < 0 || dow >= 7) return;
                      final day = startDay.add(Duration(days: week * 7 + dow));
                      if (day.isAfter(today)) return;
                      final count = activityDays[dayKey(day)] ?? 0;
                      final date = _date(day, lang);
                      setLocal(() => tooltip = count == 0
                          ? trf('profile_no_activity_on', lang, {'date': date})
                          : trf(count == 1 ? 'profile_activity_on_one' : 'profile_activity_on_many', lang,
                              {'n': count, 'date': date}));
                    },
                    child: SizedBox(
                      width: totalWeeks * _step,
                      height: 7 * _step - _gap,
                      child: CustomPaint(
                        painter: _HeatmapPainter(
                          startDay: startDay,
                          today: today,
                          totalWeeks: totalWeeks,
                          activityDays: activityDays,
                          cellColor: cellColor,
                          cellSize: _cellSize,
                          gap: _gap,
                          drawn: drawn,
                        ),
                      ),
                    ),
                  ),
                ),
                if (tooltip != null) ...[
                  const SizedBox(height: 6),
                  Text(tooltip!,
                      style: TextStyle(fontSize: 11, color: scheme.onSurface.withValues(alpha: 0.55))),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(tr('profile_less', lang), style: legendStyle),
            const SizedBox(width: 4),
            for (final color in levels)
              Container(
                width: _cellSize,
                height: _cellSize,
                margin: const EdgeInsets.only(left: 3),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
              ),
            const SizedBox(width: 4),
            Text(tr('profile_more', lang), style: legendStyle),
          ],
        ),
      ],
    );
  }
}

class _HeatmapPainter extends CustomPainter {
  final DateTime startDay;
  final DateTime today;
  final int totalWeeks;
  final Map<String, int> activityDays;
  final Color Function(int count) cellColor;
  final double cellSize;
  final double gap;

  /// How much of the map has been drawn in (0 none, 1 all): the weeks come
  /// in one after the other from the latest back.
  final Animation<double> drawn;

  /// How many weeks are fading in at once at the edge of the sweep.
  static const _sweepEdge = 6;

  _HeatmapPainter({
    required this.startDay,
    required this.today,
    required this.totalWeeks,
    required this.activityDays,
    required this.cellColor,
    required this.cellSize,
    required this.gap,
    required this.drawn,
  }) : super(repaint: drawn);

  @override
  void paint(Canvas canvas, Size size) {
    final step = cellSize + gap;
    final paint = Paint();

    final swept = drawn.value * (totalWeeks + _sweepEdge);
    for (int week = 0; week < totalWeeks; week++) {
      final shown = ((swept - (totalWeeks - 1 - week)) / _sweepEdge).clamp(0.0, 1.0);
      if (shown == 0) continue;
      for (int dow = 0; dow < 7; dow++) {
        final day = startDay.add(Duration(days: week * 7 + dow));
        if (day.isAfter(today)) continue;
        final color = cellColor(activityDays[ActivityHeatmap.dayKey(day)] ?? 0);
        paint.color = shown == 1 ? color : color.withValues(alpha: color.a * shown);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(week * step, dow * step, cellSize, cellSize),
            const Radius.circular(2),
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_HeatmapPainter old) =>
      old.activityDays != activityDays || old.today != today || old.drawn != drawn;
}
