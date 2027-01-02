import 'package:dungeon_master_tool/core/utils/json_equals.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('compares nested maps and lists by value', () {
    Map<String, dynamic> card() => {
      'name': 'Aboleth',
      'hp': 150,
      'tags': ['a', 1, null],
      'stats': {'STR': 21, 'DEX': 9},
    };
    expect(jsonEquals(card(), card()), isTrue);
    expect(jsonEquals(card(), card()..['hp'] = 151), isFalse);
    expect(jsonEquals(card(), card()..remove('hp')), isFalse);
    expect(jsonEquals(card(), card()..['tags'] = ['a', null, 1]), isFalse);
  });

  test('a null value is not a missing key', () {
    expect(jsonEquals({'a': null}, {'b': null}), isFalse);
    expect(jsonEquals({'a': null}, <String, dynamic>{}), isFalse);
  });

  test('a list is not a map', () {
    expect(jsonEquals(<dynamic>[], <String, dynamic>{}), isFalse);
  });
}
