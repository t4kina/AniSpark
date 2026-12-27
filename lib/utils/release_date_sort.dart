import 'package:flutter/foundation.dart';

import 'fuzzy_date.dart';

/// A copy of the list [entries] by when their anime or manga came out.
/// Those without a date go last either way, and those of the same date keep
/// their order.
List<Map<String, dynamic>> sortedByReleaseDate(List<Map<String, dynamic>> entries, {required bool newestFirst}) {
  final dated = <(int, Map<String, dynamic>)>[];
  final undated = <Map<String, dynamic>>[];
  for (final entry in entries) {
    final date = _sortableDate(entry);
    if (date == null) {
      undated.add(entry);
    } else {
      dated.add((date, entry));
    }
  }
  // Unlike List.sort, this keeps equals in order.
  mergeSort(dated, compare: (a, b) => newestFirst ? b.$1.compareTo(a.$1) : a.$1.compareTo(b.$1));
  return [for (final (_, entry) in dated) entry, ...undated];
}

/// The start date as yyyymmdd, zeros for an unknown month or day (as AniList
/// sorts them); null without a year.
int? _sortableDate(Map<String, dynamic> entry) {
  final date = FuzzyDate.fromJson((entry['media'] as Map?)?['startDate']);
  final year = date.year;
  return year == null ? null : year * 10000 + (date.month ?? 0) * 100 + (date.day ?? 0);
}
