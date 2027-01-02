import 'package:flutter_test/flutter_test.dart';
import 'package:slimsocial_for_facebook/widgets/groups_auto_sync.dart';

void main() {
  test('adds neither a saved place nor one deleted earlier', () {
    expect(
      newSyncedPlaces(
        [
          'https://www.facebook.com/groups/a/',
          'https://www.facebook.com/groups/b/',
          'https://www.facebook.com/groups/c/',
        ],
        saved: ['https://m.facebook.com/groups/a'],
        seen: ['facebook.com/groups/b'],
      ),
      ['https://www.facebook.com/groups/c/'],
    );
  });

  test('is due once a day by default', () {
    final now = DateTime(2027, 1, 2);
    final hourAgo = now.millisecondsSinceEpoch - 3600000;
    expect(groupsSyncDue(now, done: 0, tried: 0), true);
    expect(groupsSyncDue(now, done: hourAgo, tried: 0), false);
  });

  test('removes only what two full reads miss', () {
    const left = 'facebook.com/groups/left';
    final first = syncRemovals(
      present: {},
      seen: [left, 'facebook.com/somepage'],
      missing: {},
      groups: true,
    );
    expect(first.remove, isEmpty);
    expect(first.missing, {left});

    final second = syncRemovals(
      present: {},
      seen: [left],
      missing: first.missing,
      groups: true,
    );
    expect(second.remove, {left});
    expect(second.missing, isEmpty);
  });

  test('a daily time that passed while closed is still due', () {
    final done = DateTime(2027, 1, 1, 9).millisecondsSinceEpoch;
    bool due(DateTime now) =>
        groupsSyncDue(now, done: done, tried: 0, at: 8 * 60);
    expect(due(DateTime(2027, 1, 2, 7)), false);
    expect(due(DateTime(2027, 1, 2, 11)), true);
  });

  test('waits for a chosen weekday', () {
    //1 January 2027 is a Friday
    final done = DateTime(2027, 1, 1, 9).millisecondsSinceEpoch;
    bool due(DateTime now) => groupsSyncDue(
          now,
          done: done,
          tried: 0,
          at: 8 * 60,
          days: {DateTime.monday},
        );
    expect(due(DateTime(2027, 1, 3, 12)), false);
    expect(due(DateTime(2027, 1, 5, 12)), true);
  });
}
