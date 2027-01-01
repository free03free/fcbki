import 'package:flutter_test/flutter_test.dart';
import 'package:slimsocial_for_facebook/screens/blocked_words_page.dart';

void main() {
  test('splits on both commas and keeps a sentence whole', () {
    expect(
      splitBlockedInput('كلمة ، جملة طويلة جدا ، free , how  are you\nقصير'),
      ['كلمة', 'جملة طويلة جدا', 'free', 'how are you', 'قصير'],
    );
  });

  test('drops repeats and single letters', () {
    expect(
      mergeBlockedEntries(['Free'], ['free , a , مدرسة , مدرسه , 猫']),
      ['Free', 'مدرسة', '猫'],
    );
  });

  test('a sentence matches across extra spaces', () {
    final pattern = blockedPattern(['how are you'], exact: true);
    expect(RegExp(pattern, unicode: true).hasMatch('so how   are\nyou?'), true);
  });
}
