/// Shared option search and highlight rules for [BeuiCombobox] and
/// [BeuiMultiSelect]: the Flutter port of upstream
/// `combobox/use-filtered-options.ts` and `combobox/use-active-option.ts`.
///
/// Both widgets filter the same way and move the highlight the same way. They
/// differ only in what a pick does, so the rules live here once.
library;

/// The default option filter: the trimmed, case-folded [query] must appear as a
/// subsequence of [value] followed by its [keywords], in order.
///
/// Source `defaultOptionFilter`: `[value, ...keywords].join(" ")` is walked once,
/// and a query character matches the next haystack character that equals it.
bool beuiOptionSubsequenceMatch(
  String value,
  String query,
  List<String> keywords,
) {
  final needle = query.trim().toLowerCase().runes.toList();
  if (needle.isEmpty) return true;
  final haystack = <String>[value, ...keywords].join(' ').toLowerCase();
  var index = 0;
  for (final character in haystack.runes) {
    if (character == needle[index]) index++;
    if (index == needle.length) return true;
  }
  return false;
}

/// The row the highlight rests on when no pointer or key has moved it: the
/// selection when it can be chosen, else the first enabled row. Null when no row
/// can be chosen.
///
/// [enabled] lists the visible, enabled values in list order. A disabled row is
/// never the highlight, because Enter would then refuse to pick it.
String? beuiRestingActiveOption({
  required List<String> enabled,
  String? selected,
}) {
  if (enabled.isEmpty) return null;
  if (selected != null && enabled.contains(selected)) return selected;
  return enabled.first;
}

/// The highlight after a list change: [current] stays when it is still an
/// enabled, visible row, otherwise it falls back to [beuiRestingActiveOption].
String? beuiKeptActiveOption({
  required String? current,
  required List<String> enabled,
  String? selected,
}) {
  if (current != null && enabled.contains(current)) return current;
  return beuiRestingActiveOption(enabled: enabled, selected: selected);
}

/// The highlight moved by [delta] among [enabled] rows, wrapping at both ends.
/// With no highlight yet, a positive step takes the first row and a negative
/// step takes the last.
String? beuiSteppedActiveOption({
  required String? current,
  required List<String> enabled,
  required int delta,
}) {
  if (enabled.isEmpty) return null;
  final index = current == null ? -1 : enabled.indexOf(current);
  if (index < 0) return delta >= 0 ? enabled.first : enabled.last;
  final length = enabled.length;
  final next = ((index + delta) % length + length) % length;
  return enabled[next];
}

/// The first or last enabled row (Home and End). Null when none is enabled.
String? beuiEdgeActiveOption({
  required List<String> enabled,
  required bool last,
}) {
  if (enabled.isEmpty) return null;
  return last ? enabled.last : enabled.first;
}
