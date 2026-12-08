import 'package:flutter_test/flutter_test.dart';
import 'package:useful_tools/services/text_tool_service.dart';

void main() {
  test('counts words, characters, and reading time', () {
    final result = countText('A short test.');

    expect(result.words, 3);
    expect(result.characters, 13);
    expect(result.charactersWithoutSpaces, 11);
    expect(result.readingMinutes, 1);
  });

  test('returns zero counts for blank input', () {
    final result = countText(' \n\t');

    expect(result.words, 0);
    expect(result.characters, 3);
    expect(result.charactersWithoutSpaces, 0);
    expect(result.readingMinutes, 0);
  });

  test('counts emoji as one character', () {
    final result = countText('Hi 👋');

    expect(result.characters, 4);
    expect(result.charactersWithoutSpaces, 3);
  });
}
