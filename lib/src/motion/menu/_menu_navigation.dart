import 'dart:async';

/// How long typed letters stay in the typeahead buffer (source
/// `TYPEAHEAD_RESET`).
const Duration beuiMenuTypeaheadReset = Duration(milliseconds: 500);

/// Keyboard movement for one menu panel: arrows, Home, End and typeahead.
///
/// Shared by the dropdown, context, select, combobox and multi-select menus so
/// every panel moves the same way (source `menu/use-menu-navigation.ts`). Rows
/// are addressed by index into a parallel list of [enabled] flags and [texts],
/// and a disabled row is never a stop. Pure Dart: the caller owns focus and
/// the highlight, and calls [dispose] with its state.
class BeuiMenuNavigator {
  String _query = '';
  Timer? _timer;

  /// Whether [char] is typeahead input: a printable character with no command
  /// modifier. A space with nothing typed yet presses the row instead.
  static bool isTypeahead(String char, {required bool command}) {
    if (char.isEmpty || command) return false;
    final code = char.codeUnitAt(0);
    return char.length == 1 && code >= 32;
  }

  /// Whether a space with an empty buffer should fall through to the row.
  bool presses(String char) => char == ' ' && _query.isEmpty;

  /// The row one step [forward] or back from [current] (-1 when no row has
  /// the highlight), skipping disabled rows and wrapping. Null when no row is
  /// enabled.
  int? arrow({
    required int current,
    required List<bool> enabled,
    required bool forward,
  }) {
    final ids = _enabledIds(enabled);
    if (ids.isEmpty) return null;
    final pos = ids.indexOf(current);
    if (pos < 0) return forward ? ids.first : ids.last;
    return ids[(pos + (forward ? 1 : -1) + ids.length) % ids.length];
  }

  /// The first or last enabled row, for Home and End.
  int? edge({required List<bool> enabled, required bool first}) {
    final ids = _enabledIds(enabled);
    if (ids.isEmpty) return null;
    return first ? ids.first : ids.last;
  }

  /// Adds [char] to the typeahead buffer and returns the enabled row whose
  /// text starts with it. The search starts after [current], so repeating one
  /// letter cycles through its matches. Null when no row matches.
  int? typeahead(
    String char, {
    required int current,
    required List<String> texts,
    required List<bool> enabled,
  }) {
    _query += char.toLowerCase();
    _timer?.cancel();
    _timer = Timer(beuiMenuTypeaheadReset, () => _query = '');
    final ids = _enabledIds(enabled);
    final pos = ids.indexOf(current);
    final ordered = [...ids.sublist(pos + 1), ...ids.sublist(0, pos + 1)];
    final typed = _query;
    final repeated =
        typed.length > 1 && typed.split('').every((c) => c == typed[0]);
    final needle = repeated ? typed[0] : typed;
    for (final id in ordered) {
      if (texts[id].trim().toLowerCase().startsWith(needle)) return id;
    }
    return null;
  }

  /// Forgets the typed letters, so the next key starts a new search.
  void reset() {
    _timer?.cancel();
    _timer = null;
    _query = '';
  }

  /// Forgets the buffer and stops its timer. Call when the menu is disposed.
  void dispose() => reset();

  static List<int> _enabledIds(List<bool> enabled) => [
    for (var i = 0; i < enabled.length; i++)
      if (enabled[i]) i,
  ];
}
