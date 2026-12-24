/// Ranked command search: the Flutter port of upstream `lib/command-search.ts`.
///
/// Every query word must match. Direct name matches rank first, and a command
/// that needed a long keyword (a description) shows only when nothing matched
/// by name, group or short keyword.
library;

/// A keyword longer than this many words is prose (a description), not an
/// alias, and only ever matches as a fallback.
const int _proseWords = 3;

const String _accented =
    'àáâãäåāăąçćĉċčďèéêëēĕėęěĝğġģĥìíîïĩīĭįĵķĺļľñńņňòóôõöōŏőŕŗřśŝşšţťùúûüũūŭůűųŵýÿŷźżž';
const String _plain =
    'aaaaaaaaacccccdeeeeeeeeegggghiiiiiiiijklllnnnnoooooooorrrssssttuuuuuuuuuuwyyyzzz';

String _normalize(String value) {
  final spaced = value
      .replaceAllMapped(
        RegExp('([a-z])([A-Z])'),
        (match) => '${match[1]} ${match[2]}',
      )
      .toLowerCase();
  final folded = StringBuffer();
  for (final rune in spaced.runes) {
    final character = String.fromCharCode(rune);
    final at = _accented.indexOf(character);
    folded.write(at < 0 ? character : _plain[at]);
  }
  return folded
      .toString()
      .replaceAll(RegExp(r'\p{M}', unicode: true), '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
}

/// The label: whole words, word starts, then abbreviations. Never the middle of
/// a word: "tab" finds Tabs and Table, not Sortable List.
int _labelScore(String token, String label) {
  final words = label.split(' ');
  if (words.contains(token)) return 100;
  if (words.any((word) => word.startsWith(token))) return 80;
  // Short queries stay precise; an abbreviation may skip at most two letters of
  // a word.
  if (token.length < 3) return 0;
  for (final word in words) {
    if (word.length - token.length > 2) continue;
    var matched = 0;
    for (var i = 0; i < word.length && matched < token.length; i++) {
      if (word[i] == token[matched]) matched++;
    }
    if (matched == token.length) return 20;
  }
  return 0;
}

/// Groups, aliases and prose: whole words and word starts only.
int _wordScore(String token, String field, int exact, int prefix) {
  final words = field.split(' ');
  if (words.contains(token)) return exact;
  if (token.length >= 2 && words.any((word) => word.startsWith(token))) {
    return prefix;
  }
  return 0;
}

int _best(Iterable<int> scores) =>
    scores.fold(0, (best, score) => score > best ? score : best);

/// The [items] that match [query], best first. A blank query returns them all in
/// their own order, and equal scores keep it too.
List<T> beuiSearchCommands<T>(
  List<T> items,
  String query, {
  required String Function(T item) label,
  required String? Function(T item) group,
  required List<String> Function(T item) keywords,
}) {
  final normalized = _normalize(query);
  if (normalized.isEmpty) return items;
  final tokens = normalized.split(' ');

  final matches = <({T item, int index, int score, bool strong})>[];
  for (final (index, item) in items.indexed) {
    final name = _normalize(label(item));
    final heading = _normalize(group(item) ?? '');
    final words = keywords(item).map(_normalize).where((k) => k.isNotEmpty);
    final aliases = words.where((k) => k.split(' ').length <= _proseWords);
    final prose = words.where((k) => k.split(' ').length > _proseWords);

    var score = name == normalized
        ? 10000
        : name.startsWith(normalized)
        ? 2000
        : 0;
    var strong = true;
    var matched = true;
    for (final token in tokens) {
      final best = _best([
        _labelScore(token, name) + 40,
        _wordScore(token, heading, 90, 70),
        for (final alias in aliases) _wordScore(token, alias, 90, 70),
      ]);
      if (best > 40) {
        score += best;
        continue;
      }
      // Prose needs at least three letters; shorter words are everywhere.
      final fallback = token.length < 3
          ? 0
          : _best([for (final text in prose) _wordScore(token, text, 30, 20)]);
      if (fallback == 0) {
        matched = false;
        break;
      }
      score += fallback;
      strong = false;
    }
    if (matched) {
      matches.add((item: item, index: index, score: score, strong: strong));
    }
  }

  final anyStrong = matches.any((match) => match.strong);
  final shown = [
    for (final match in matches)
      if (match.strong || !anyStrong) match,
  ];
  // List.sort is not stable, so ties fall back to the original order.
  shown.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : a.index.compareTo(b.index);
  });
  return [for (final match in shown) match.item];
}
