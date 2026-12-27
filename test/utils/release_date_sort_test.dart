import 'package:anispark/utils/release_date_sort.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _entry(int id, [int? year, int? month, int? day]) => {
      'media': {
        'id': id,
        'startDate': {'year': year, 'month': month, 'day': day},
      },
    };

void main() {
  List<int> ids(List<Map<String, dynamic>> entries) => [for (final e in entries) (e['media'] as Map)['id'] as int];

  final entries = [
    _entry(1, 2013, 4, 7),
    _entry(2),
    _entry(3, 2024, 1, 5),
    _entry(4, 2013, 4, 20),
    _entry(5, 2013, 10),
  ];

  test('newest first goes by year, then month, then day, with the undated last', () {
    expect(ids(sortedByReleaseDate(entries, newestFirst: true)), [3, 5, 4, 1, 2]);
  });

  test('oldest first is the other way round, with the undated still last', () {
    expect(ids(sortedByReleaseDate(entries, newestFirst: false)), [1, 4, 5, 3, 2]);
  });

  test('entries of the same date keep the order they came in', () {
    // Enough of them for an unstable sort to show.
    final sameDay = [for (var i = 0; i < 60; i++) _entry(i, 2020, 1, 1)];
    expect(ids(sortedByReleaseDate(sameDay, newestFirst: true)), [for (var i = 0; i < 60; i++) i]);
    expect(ids(sortedByReleaseDate(sameDay, newestFirst: false)), [for (var i = 0; i < 60; i++) i]);
  });

  test('lists saved before the dates were asked for still sort, and are not changed', () {
    final old = [
      {
        'media': {'id': 1},
      },
      {'media': null},
      _entry(2, 2020),
    ];
    final sorted = sortedByReleaseDate(old, newestFirst: true);
    expect(sorted.first, same(old.last));
    expect(sorted, hasLength(3));
    expect((old.first['media'] as Map)['id'], 1, reason: 'the list given is left as it was');
  });
}
