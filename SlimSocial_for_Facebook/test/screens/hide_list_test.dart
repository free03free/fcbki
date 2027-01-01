import 'package:flutter_test/flutter_test.dart';
import 'package:slimsocial_for_facebook/screens/hide_list_page.dart';

void main() {
  test('a repeated name takes the new type', () {
    final items = putHideItem(
      [
        {'t': 'Reels', 'all': false},
      ],
      'reels',
      all: true,
    );
    expect(items, [
      {'t': 'reels', 'all': true},
    ]);
  });

  test('ignores a single letter', () {
    expect(putHideItem([], 'a', all: false), isEmpty);
  });
}
