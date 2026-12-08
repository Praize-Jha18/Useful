class WordCount {
  const WordCount({
    required this.words,
    required this.characters,
    required this.charactersWithoutSpaces,
    required this.readingMinutes,
  });

  final int words;
  final int characters;
  final int charactersWithoutSpaces;
  final int readingMinutes;
}

WordCount countText(String text) {
  final trimmed = text.trim();
  final words = trimmed.isEmpty ? 0 : trimmed.split(RegExp(r'\s+')).length;
  final charactersWithoutSpaces = text
      .replaceAll(RegExp(r'\s'), '')
      .runes
      .length;
  return WordCount(
    words: words,
    characters: text.runes.length,
    charactersWithoutSpaces: charactersWithoutSpaces,
    readingMinutes: words == 0 ? 0 : (words / 200).ceil(),
  );
}
