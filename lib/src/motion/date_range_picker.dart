import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_anchored_panel.dart';
import '_announcer.dart';
import '_clip_resize_frame.dart';
import '_corner_morph.dart';
import '_engine.dart' show SingleMotionBuilder;
import '_focus_ring.dart';
import '_input_modality.dart';
import 'tooltip.dart';

const int _dayMs = Duration.millisecondsPerDay;

/// English strings for [BeuiDateRangePicker]. Override per instance with
/// `labels`, or app-wide with `BeuiLocaleProvider`.
///
/// Namespace `dateRangePicker`, the same keys as the source's
/// `dateRangePickerMessages`. `{label}` and `{summary}` fill the trigger's
/// name, `{count}` the day count, `{date}`, `{from}`, `{to}` and `{name}` the
/// selection announcements, and `{year}`, `{start}` and `{end}` the choices.
const Map<String, String> beuiDateRangePickerMessages = {
  'label': 'Choose a date range',
  'placeholder': 'Select dates',
  'triggerLabel': '{label}: {summary}',
  'selectEnd': 'Select end',
  'startDate': 'Start date',
  'endDate': 'End date',
  'selectDate': 'Select date',
  'chooseMonth': 'Choose month',
  'chooseYear': 'Choose year',
  'previousMonth': 'Previous month',
  'nextMonth': 'Next month',
  'previousYear': 'Previous year',
  'nextYear': 'Next year',
  'previousYears': 'Previous years',
  'nextYears': 'Next years',
  'monthChoices': 'Choose a month in {year}',
  'yearChoices': 'Choose a year from {start} to {end}',
  'help':
      'Use arrow keys to navigate dates, Home and End for the week, Page Up and Page Down for months, Shift with Page Up or Page Down for years. Enter or Space selects a date. Use the month and year buttons to jump directly. In the month or year choices, use arrow keys to move and Escape to return.',
  'daySelected': '{count} day selected',
  'daysSelected': '{count} days selected',
  'chooseStartDate': 'Choose a start date',
  'chooseEndDate': 'Choose an end date',
  'clear': 'Clear',
  'clearLabel': 'Clear date range',
  'startSelected': 'Start date {date}. Choose an end date.',
  'rangeUnavailable':
      'This range includes unavailable dates. Choose another end date.',
  'rangeSelected': '{from} to {to} selected.',
  'cleared': 'Date range cleared.',
  'presetSelected': '{name} selected.',
  'singleLabel': 'Choose a date',
  'singleSummaryLabel': 'Date',
  'singlePlaceholder': 'Select a date',
  'singleSelected': '{date} selected.',
  'singleClearLabel': 'Clear date',
  'singleCleared': 'Date cleared.',
};

/// Whether a picker chooses a span of days or one day.
enum BeuiDateRangePickerMode {
  /// Two dates, or a preset, with the days between them selected.
  range,

  /// One day. The value's `from` is the day, and `to` repeats it.
  single,
}

/// Side of the trigger on which the date panel is placed.
enum BeuiDateRangePickerSide { bottom, top }

/// Horizontal alignment of the date panel relative to its trigger.
enum BeuiDateRangePickerAlignment { start, end }

/// A calendar date range. Dates are ISO-8601 calendar strings (`YYYY-MM-DD`)
/// so selecting a day never depends on the device's time zone.
@immutable
class BeuiDateRange {
  /// Creates a range from [from] through the optional [to] date.
  const BeuiDateRange({required this.from, this.to});

  /// Inclusive first day of the range.
  final String from;

  /// Inclusive final day. Null means the user is still choosing an end date.
  final String? to;

  @override
  bool operator ==(Object other) =>
      other is BeuiDateRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

/// A named quick-select range for [BeuiDateRangePicker].
@immutable
class BeuiDateRangePreset {
  /// Creates a preset with an accessible [label] and [value].
  const BeuiDateRangePreset({required this.label, required this.value});

  /// The text shown on the preset button and announced when selected.
  final String label;

  /// The date range selected by this preset.
  final BeuiDateRange value;
}

/// Composable date-range calendar, either inline or anchored to a popover.
///
/// Pass [value] and [onChanged] for controlled state, or omit [value] and seed
/// [defaultValue] for internal state. Dates and bounds use `YYYY-MM-DD`.
/// Supply [children] to compose [BeuiDateRangePickerTrigger] and
/// [BeuiDateRangePickerContent]; with no children, an inline calendar is shown.
class BeuiDateRangePicker extends StatefulWidget {
  /// Creates a date-range picker.
  const BeuiDateRangePicker({
    this.mode = BeuiDateRangePickerMode.range,
    this.value,
    this.defaultValue,
    this.onChanged,
    this.defaultMonth,
    this.min,
    this.max,
    this.isDateDisabled,
    this.presets = const <BeuiDateRangePreset>[],
    this.locale,
    this.label,
    this.enabled = true,
    this.autoFocus = false,
    this.showSummary = true,
    this.closeOnSelect = false,
    this.open,
    this.defaultOpen = false,
    this.onOpenChanged,
    this.children,
    this.labels,
    super.key,
  });

  /// [BeuiDateRangePickerMode.range] chooses a span; `single` chooses one day.
  final BeuiDateRangePickerMode mode;

  /// Controlled range. Null is a valid controlled empty value; use
  /// [defaultValue] for an uncontrolled picker.
  final BeuiDateRange? value;

  /// Initial range in uncontrolled mode.
  final BeuiDateRange? defaultValue;

  /// Called after a range changes or is cleared.
  final ValueChanged<BeuiDateRange?>? onChanged;

  /// Initial visible date; defaults to the selected start or today.
  final String? defaultMonth;

  /// Earliest selectable day, inclusive.
  final String? min;

  /// Latest selectable day, inclusive.
  final String? max;

  /// Returns true for dates that cannot be selected.
  final bool Function(String date)? isDateDisabled;

  /// Optional quick-select ranges displayed in the footer.
  final List<BeuiDateRangePreset> presets;

  /// BCP 47 locale for the Material date formats. Null uses the ambient
  /// locale.
  final String? locale;

  /// Accessible name for the calendar and trigger. Null uses the translated
  /// default.
  final String? label;

  /// Whether the picker can be changed or opened.
  final bool enabled;

  /// Move focus to the active date after the inline calendar mounts.
  final bool autoFocus;

  /// Whether the start/end summary is shown in the default calendar.
  final bool showSummary;

  /// Close the popover after a full range, a single day or a preset.
  final bool closeOnSelect;

  /// Controlled popover state. Null selects uncontrolled mode.
  final bool? open;

  /// Initial popover state in uncontrolled mode.
  final bool defaultOpen;

  /// Called when the popover opens or closes.
  final ValueChanged<bool>? onOpenChanged;

  /// Composed trigger/content parts. Omit for an inline calendar.
  final List<Widget>? children;

  /// Overrides any built-in English string, by key of
  /// [beuiDateRangePickerMessages]. Wins over `BeuiLocaleProvider`.
  final BeuiMessages? labels;

  @override
  State<BeuiDateRangePicker> createState() => _BeuiDateRangePickerState();
}

enum _View { days, months, years }

enum _Return { none, months, years }

class _BeuiDateRangePickerState extends State<BeuiDateRangePicker> {
  late BeuiDateRange? _internalValue;
  late bool _internalOpen;
  late bool _valueControlled;
  late String _today;
  late String _month;
  late String _cursor;
  String? _preview;
  String _announcement = '';
  int _direction = 1;
  _View _view = _View.days;
  int _yearPage = 0;
  bool _focusChoices = false;
  _Return _returnTo = _Return.none;
  bool _gridFocused = false;
  BeuiTranslator? _translator;
  MaterialLocalizations? _material;
  final GlobalKey _triggerKey = GlobalKey();
  final FocusNode _gridFocus = FocusNode(debugLabel: 'date range calendar');
  final FocusNode _triggerFocus = FocusNode(debugLabel: 'date range trigger');
  final FocusNode _monthFocus = FocusNode(debugLabel: 'date range month');
  final FocusNode _yearFocus = FocusNode(debugLabel: 'date range year');

  /// Holds everything in the floating panel, to ask whether focus is in there.
  final FocusNode _panelFocus = FocusNode(
    debugLabel: 'date range panel',
    canRequestFocus: false,
    skipTraversal: true,
  );

  bool get _single => widget.mode == BeuiDateRangePickerMode.single;
  bool get _isOpen => widget.open ?? _internalOpen;

  static BeuiDateRange? _asSingle(BeuiDateRange? range) => range == null
      ? null
      : range.to == range.from
      ? range
      : BeuiDateRange(from: range.from, to: range.from);

  BeuiDateRange? get _value {
    final raw = _valueControlled ? widget.value : _internalValue;
    return _single ? _asSingle(raw) : raw;
  }

  BeuiTranslator get _t => _translator!;
  String _tr(String key, [Map<String, Object>? values]) => _t(key, values);
  String get _label => widget.label ?? _tr(_single ? 'singleLabel' : 'label');

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    _validateProps(widget);
    _internalValue = widget.defaultValue;
    _internalOpen = widget.defaultOpen;
    _valueControlled =
        widget.value != null ||
        (widget.onChanged != null && widget.defaultValue == null);
    _today = _todayIso();
    _month = _monthOf(_clampMonth(_initialDate()));
    _cursor = _value?.from ?? _initialDate();
    _yearPage = _clampYearPage(_yearOf(_month) ~/ 12 * 12);
    if ((widget.autoFocus && widget.children == null) ||
        (_isOpen && _autoFocusContent)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _gridFocus.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(covariant BeuiDateRangePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != null) _valueControlled = true;
    _validateProps(widget);
    if (oldWidget.defaultMonth != widget.defaultMonth &&
        widget.defaultMonth != null) {
      _month = _monthOf(_clampMonth(widget.defaultMonth!));
    }
    _month = _clampMonth(_month);
    final wasOpen = oldWidget.open ?? _internalOpen;
    if (widget.open != null && wasOpen != _isOpen) {
      if (_isOpen) _startSession();
      _moveFocus();
    }
  }

  @override
  void dispose() {
    BeuiInputModality.detach();
    _gridFocus.dispose();
    _triggerFocus.dispose();
    _monthFocus.dispose();
    _yearFocus.dispose();
    _panelFocus.dispose();
    super.dispose();
  }

  void _validateProps(BeuiDateRangePicker props) {
    if (props.min != null) _parseDate(props.min!);
    if (props.max != null) _parseDate(props.max!);
    if (props.defaultMonth != null) _parseDate(props.defaultMonth!);
    if (props.min != null &&
        props.max != null &&
        props.min!.compareTo(props.max!) > 0) {
      throw ArgumentError('Date range picker min must not exceed max.');
    }
    final value = props.value ?? props.defaultValue;
    if (value != null) {
      _parseDate(value.from);
      if (value.to != null) {
        _parseDate(value.to!);
        if (value.to!.compareTo(value.from) < 0) {
          throw ArgumentError('Date range must be ordered.');
        }
      }
    }
  }

  String _todayIso() {
    final now = clock.now();
    return _iso(DateTime.utc(now.year, now.month, now.day));
  }

  /// The month shown first: the prop, then the selected start, then today
  /// held inside the bounds. Reopening uses the same rule.
  String _initialDate() {
    final min = widget.min;
    final max = widget.max;
    return widget.defaultMonth ??
        _value?.from ??
        (min != null && _today.compareTo(min) < 0
            ? min
            : max != null && _today.compareTo(max) > 0
            ? max
            : _today);
  }

  String _clampMonth(String date) {
    final min = widget.min;
    final max = widget.max;
    if (min != null && date.compareTo(_monthOf(min)) < 0) return _monthOf(min);
    if (max != null && date.compareTo(_monthOf(max)) > 0) return _monthOf(max);
    return date;
  }

  int get _minYear => widget.min == null ? 0 : _yearOf(widget.min!);
  int get _maxYear => widget.max == null ? 9999 : _yearOf(widget.max!);
  int get _firstYearPage => _minYear;
  int get _lastYearPage => math.max(_minYear, _maxYear - 11);
  int _clampYearPage(int page) =>
      math.min(_lastYearPage, math.max(_firstYearPage, page));
  int get _yearPageEnd => math.min(_yearPage + 11, _maxYear);

  bool _unavailable(String date) {
    return !widget.enabled ||
        (widget.min != null && date.compareTo(widget.min!) < 0) ||
        (widget.max != null && date.compareTo(widget.max!) > 0) ||
        (widget.isDateDisabled?.call(date) ?? false);
  }

  bool _rangeAvailable(BeuiDateRange range) {
    if (_single) return !_unavailable(range.from);
    final end = range.to ?? range.from;
    if (end.compareTo(range.from) < 0 ||
        _unavailable(range.from) ||
        _unavailable(end)) {
      return false;
    }
    // Only scan the days between the ends when the consumer supplies
    // unavailable dates.
    if (widget.isDateDisabled != null) {
      for (
        var date = _addDays(range.from, 1);
        date.compareTo(end) < 0;
        date = _addDays(date, 1)
      ) {
        if (_unavailable(date)) return false;
      }
    }
    return true;
  }

  bool get _autoFocusContent {
    for (final child in widget.children ?? const <Widget>[]) {
      if (child is BeuiDateRangePickerContent) return child.autoFocus;
    }
    return true;
  }

  void _startSession() {
    _month = _monthOf(_clampMonth(_initialDate()));
    _cursor = _value?.from ?? _initialDate();
    _preview = null;
    _view = _View.days;
    _focusChoices = false;
    _announcement = '';
  }

  void _setOpen(bool next) {
    // A picker disabled while it is open must still close.
    if (next == _isOpen || (next && !widget.enabled)) return;
    if (widget.open == null) {
      setState(() {
        _internalOpen = next;
        if (next) _startSession();
      });
      _moveFocus();
    }
    widget.onOpenChanged?.call(next);
  }

  /// Puts focus in the panel that just opened, or takes it out of the one that
  /// just closed. A parent that holds `open` gets here once it has agreed.
  void _moveFocus() {
    if (!_isOpen) {
      if (!_panelFocus.hasFocus) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _triggerFocus.requestFocus();
      });
      return;
    }
    if (!_autoFocusContent) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isOpen) return;
      _gridFocus.requestFocus();
      for (final child in widget.children ?? const <Widget>[]) {
        if (child is BeuiDateRangePickerContent) {
          child.onOpenAutoFocus?.call(_gridFocus);
        }
      }
    });
  }

  void _change(BeuiDateRange? range) {
    final next = _single ? _asSingle(range) : range;
    if (!widget.enabled || (next != null && !_rangeAvailable(next))) return;
    setState(() {
      if (!_valueControlled) _internalValue = next;
      _preview = null;
    });
    widget.onChanged?.call(next);
    if (next?.to != null && widget.closeOnSelect && _isOpen) _setOpen(false);
  }

  void _announce(String message) => setState(() => _announcement = message);

  void _setGridFocused(bool value) {
    if (_gridFocused != value) setState(() => _gridFocused = value);
  }

  void _selectDate(String date) {
    if (_unavailable(date)) return;
    setState(() => _cursor = date);
    final value = _value;
    if (_single) {
      _change(BeuiDateRange(from: date));
      _announce(_tr('singleSelected', {'date': _fullDate(date)}));
    } else if (value == null || value.to != null) {
      _change(BeuiDateRange(from: date));
      _announce(_tr('startSelected', {'date': _fullDate(date)}));
    } else {
      final next = _orderedRange(value.from, date);
      if (!_rangeAvailable(next)) {
        _announce(_tr('rangeUnavailable'));
        return;
      }
      _change(next);
      _announce(
        _tr('rangeSelected', {
          'from': _shortDate(next.from),
          'to': _shortDate(next.to!),
        }),
      );
    }
  }

  /// Moves [offset] months, keeping the active day, unless that leaves the
  /// bounds.
  void _navigate(int offset, {bool focus = false}) {
    final next = _shiftMonth(_active ?? _month, offset);
    if ((widget.min != null &&
            _monthOf(next).compareTo(_monthOf(widget.min!)) < 0) ||
        (widget.max != null &&
            _monthOf(next).compareTo(_monthOf(widget.max!)) > 0)) {
      return;
    }
    setState(() {
      _direction = offset > 0 ? 1 : -1;
      _month = _monthOf(next);
      _cursor = next;
      _preview = null;
    });
    if (focus) _gridFocus.requestFocus();
  }

  KeyEventResult _handleDateKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.pageUp ||
        key == LogicalKeyboardKey.pageDown) {
      final shift = HardwareKeyboard.instance.isShiftPressed;
      _navigate(
        (key == LogicalKeyboardKey.pageUp ? -1 : 1) * (shift ? 12 : 1),
        focus: true,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
      final active = _active;
      if (active != null) _selectDate(active);
      return KeyEventResult.handled;
    }
    final base = _active ?? _month;
    final weekday = _parseDate(base).weekday % 7;
    final offset = switch (key) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowUp => -7,
      LogicalKeyboardKey.arrowDown => 7,
      LogicalKeyboardKey.home => -weekday,
      LogicalKeyboardKey.end => 6 - weekday,
      _ => null,
    };
    if (offset == null) return KeyEventResult.ignored;
    var next = _addDays(base, offset);
    // Arrow navigation skips unavailable dates; Home and End stay in the week.
    if (key != LogicalKeyboardKey.home && key != LogicalKeyboardKey.end) {
      final step = offset.sign;
      var attempts = 0;
      while (_unavailable(next) && attempts++ < 366) {
        if ((widget.min != null && next.compareTo(widget.min!) < 0) ||
            (widget.max != null && next.compareTo(widget.max!) > 0)) {
          return KeyEventResult.handled;
        }
        next = _addDays(next, step);
      }
    }
    if (_unavailable(next)) return KeyEventResult.handled;
    final value = _value;
    setState(() {
      _direction = _monthOf(next).compareTo(_month) >= 0 ? 1 : -1;
      _month = _monthOf(next);
      _cursor = next;
      _preview = value != null && value.to == null ? next : null;
    });
    return KeyEventResult.handled;
  }

  /// The day that holds keyboard focus: the cursor, or the month's first
  /// available day when the cursor is outside it.
  String? get _active {
    if (_view != _View.days) return null;
    final cursor = _cursor;
    if (_monthOf(cursor) == _month && !_unavailable(cursor)) return cursor;
    for (final date in _daysIn(_month)) {
      if (!_unavailable(date)) return date;
    }
    return null;
  }

  BeuiDateRange? get _shownRange {
    final value = _value;
    if (value != null && value.to == null && _preview != null) {
      final candidate = _orderedRange(value.from, _preview!);
      if (_rangeAvailable(candidate)) return candidate;
    }
    return value;
  }

  void _previewDate(String date) {
    final value = _value;
    if (value == null || value.to != null || _unavailable(date)) return;
    if (!_rangeAvailable(_orderedRange(value.from, date))) return;
    if (_preview != date) setState(() => _preview = date);
  }

  void _clearPreview() {
    if (_preview != null) setState(() => _preview = null);
  }

  void _closeChoices() {
    setState(() {
      _returnTo = _view == _View.years ? _Return.years : _Return.months;
      _view = _View.days;
    });
  }

  void _openChoices(_View next) {
    if (!widget.enabled) return;
    if (_view == next) {
      _closeChoices();
      return;
    }
    setState(() {
      _preview = null;
      _focusChoices = true;
      if (next == _View.years) {
        _yearPage = _clampYearPage(
          _minYear + (_yearOf(_month) - _minYear) ~/ 12 * 12,
        );
      }
      _view = next;
    });
  }

  void _goToMonth(String next) {
    if (!widget.enabled) return;
    final clamped = _clampMonth(next);
    setState(() {
      _direction = clamped.compareTo(_month) >= 0 ? 1 : -1;
      _month = clamped;
      _cursor = clamped;
      _preview = null;
    });
    _closeChoices();
  }

  void _page(int step) {
    if (_view == _View.years) {
      final next = _clampYearPage(_yearPage + step * 12);
      setState(() {
        _focusChoices = false;
        _direction = step;
        if (next == _firstYearPage || next == _lastYearPage) {
          _returnTo = _Return.years;
        }
        _yearPage = next;
      });
    } else if (_view == _View.months) {
      final clamped = _clampMonth(_shiftMonth(_month, step * 12));
      setState(() {
        _focusChoices = false;
        _direction = step;
        _month = clamped;
        _cursor = clamped;
      });
      final year = _yearOf(clamped);
      if (year == _minYear || year == _maxYear) {
        _returnTo = _Return.months;
      }
    } else {
      final next = _monthOf(_shiftMonth(_active ?? _month, step));
      if ((widget.min != null && next == _monthOf(widget.min!)) ||
          (widget.max != null && next == _monthOf(widget.max!))) {
        _returnTo = _Return.months;
      }
      _navigate(step);
    }
  }

  void _clear() {
    if (!widget.enabled) return;
    if (_view != _View.days) {
      _returnTo = _view == _View.years ? _Return.years : _Return.months;
    } else {
      // The button is about to be disabled, which would drop focus.
      _gridFocus.requestFocus();
    }
    _change(null);
    _announce(_tr(_single ? 'singleCleared' : 'cleared'));
  }

  void _selectPreset(BeuiDateRangePreset preset) {
    if (!_rangeAvailable(preset.value)) return;
    if (_view != _View.days) _closeChoices();
    _change(preset.value);
    setState(() {
      _direction = preset.value.from.compareTo(_month) >= 0 ? 1 : -1;
      _month = _monthOf(preset.value.from);
      _cursor = preset.value.from;
    });
    _announce(_tr('presetSelected', {'name': preset.label}));
  }

  bool _isSelectedPreset(BeuiDateRange range) {
    final value = _value;
    return value?.from == range.from && (_single || value?.to == range.to);
  }

  String _fullDate(String date) => _material!.formatFullDate(_parseDate(date));

  String _shortDate(String date) {
    final day = _parseDate(date);
    return '${_material!.formatShortMonthDay(day)}, ${_material!.formatYear(day)}';
  }

  bool get _previousBlocked {
    if (_view == _View.years) return _yearPage <= _firstYearPage;
    if (_view == _View.months) return _yearOf(_month) <= _minYear;
    final previous = _monthOf(_shiftMonth(_month, -1));
    return (_yearOf(_month) == 0 && _month.substring(5, 7) == '01') ||
        (widget.min != null && previous.compareTo(_monthOf(widget.min!)) < 0);
  }

  bool get _nextBlocked {
    if (_view == _View.years) return _yearPage >= _lastYearPage;
    if (_view == _View.months) return _yearOf(_month) >= _maxYear;
    final next = _monthOf(_shiftMonth(_month, 1));
    return (_yearOf(_month) == 9999 && _month.substring(5, 7) == '12') ||
        (widget.max != null && next.compareTo(_monthOf(widget.max!)) > 0);
  }

  @override
  Widget build(BuildContext context) {
    _translator = BeuiTranslator.of(
      context,
      'dateRangePicker',
      beuiDateRangePickerMessages,
      widget.labels,
    );
    // Focus goes back to the trigger that opened a choice list or ran out of
    // months, once the view it left has been built again.
    if (_returnTo != _Return.none) {
      final target = _returnTo == _Return.years ? _yearFocus : _monthFocus;
      _returnTo = _Return.none;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) target.requestFocus();
      });
    }
    final locale = widget.locale;
    final body = _buildBody(context);
    final scoped = _Capture(
      state: this,
      fallback: MaterialLocalizations.of(context),
      child: body,
    );
    if (locale == null) return scoped;
    final parts = locale.replaceAll('_', '-').split('-');
    // BCP 47: a script has four letters, a region two letters or three digits.
    String? part(bool Function(int length) matches) =>
        parts.skip(1).where((part) => matches(part.length)).firstOrNull;
    return Localizations.override(
      context: context,
      locale: Locale.fromSubtags(
        languageCode: parts.first,
        scriptCode: part((length) => length == 4),
        countryCode: part((length) => length == 2 || length == 3),
      ),
      child: scoped,
    );
  }

  Widget _buildBody(BuildContext context) {
    final supplied = widget.children;
    if (supplied == null) {
      return _scope(
        child: BeuiDateRangePickerCalendar(showSummary: widget.showSummary),
      );
    }
    Widget? trigger;
    BeuiDateRangePickerContent? contentPart;
    final other = <Widget>[];
    for (final child in supplied) {
      if (child is BeuiDateRangePickerTrigger) {
        trigger = child;
      } else if (child is BeuiDateRangePickerContent) {
        contentPart = child;
      } else {
        other.add(child);
      }
    }
    trigger ??= const BeuiDateRangePickerTrigger();
    final panel =
        contentPart ??
        BeuiDateRangePickerContent(
          child: BeuiDateRangePickerCalendar(showSummary: widget.showSummary),
        );
    return _scope(
      child: BeuiOverlay(
        open: _isOpen,
        barrier: true,
        barrierColor: const Color(0x00000000),
        barrierDismissible: true,
        trapFocus: false,
        onDismiss: () => _setOpen(false),
        enterDuration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 120 : 260,
        ),
        exitDuration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 120 : 200,
        ),
        overlayBuilder: (context, animation, _) => _DatePanel(
          animation: animation,
          triggerKey: _triggerKey,
          focusNode: _panelFocus,
          panel: panel,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (final child in other) child,
            KeyedSubtree(
              key: _triggerKey,
              child: _trigger(trigger as BeuiDateRangePickerTrigger),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scope({required Widget child}) =>
      _DateRangePickerScope(state: this, child: child);

  Widget _trigger(BeuiDateRangePickerTrigger trigger) =>
      _DateRangePickerScope(state: this, child: trigger);
}

/// Hands the state the [MaterialLocalizations] of the subtree it heads, so
/// its announcements and date text follow the picker's own locale.
class _Capture extends StatelessWidget {
  const _Capture({
    required this.state,
    required this.fallback,
    required this.child,
  });
  final _BeuiDateRangePickerState state;

  /// The app's own, for a locale it ships no Material translations for.
  final MaterialLocalizations fallback;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    state._material =
        Localizations.of<MaterialLocalizations>(
          context,
          MaterialLocalizations,
        ) ??
        fallback;
    return child;
  }
}

/// Shared state for composed date-range picker parts.
class _DateRangePickerScope extends InheritedWidget {
  const _DateRangePickerScope({required this.state, required super.child});
  final _BeuiDateRangePickerState state;

  static _BeuiDateRangePickerState of(BuildContext context, String part) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_DateRangePickerScope>();
    assert(scope != null, '$part must be used inside BeuiDateRangePicker.');
    return scope!.state;
  }

  @override
  bool updateShouldNotify(_DateRangePickerScope oldWidget) => true;
}

/// Calendar surface. By default it includes the summary, header, grid, and footer.
class BeuiDateRangePickerCalendar extends StatelessWidget {
  /// Creates a calendar surface.
  const BeuiDateRangePickerCalendar({this.showSummary, this.child, super.key});

  /// Override the root's summary visibility for this calendar.
  final bool? showSummary;

  /// Optional custom composition instead of the default calendar parts.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final state = _DateRangePickerScope.of(
      context,
      'BeuiDateRangePickerCalendar',
    );
    return _CalendarSurface(
      state: state,
      showSummary: showSummary ?? state.widget.showSummary,
      child: child,
    );
  }
}

class _CalendarSurface extends StatelessWidget {
  const _CalendarSurface({
    required this.state,
    required this.showSummary,
    this.child,
  });
  final _BeuiDateRangePickerState state;
  final bool showSummary;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final monthYear = state._material!.formatMonthYear(
      _parseDate(state._month),
    );
    final inPanel =
        context.dependOnInheritedWidgetOfExactType<_InPanel>() != null;
    // The panel is named by its label alone; its texts stay separate nodes.
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: state._label,
      child: LayoutBuilder(
        builder: (context, box) => Container(
          width: math.min(box.maxWidth, 320),
          // Inside the panel the panel draws the border, over this padding.
          padding: EdgeInsets.all(inPanel ? 15 : 14),
          decoration: inPanel
              ? null
              : BoxDecoration(
                  color: colors.background,
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(16),
                ),
          child:
              child ??
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (showSummary) const BeuiDateRangePickerSummary(),
                  const BeuiDateRangePickerHeader(),
                  const BeuiDateRangePickerGrid(),
                  const BeuiDateRangePickerFooter(),
                  // The month heading is spoken on every change; the status
                  // line carries selection results.
                  BeuiAnnouncer(monthYear),
                  BeuiAnnouncer(state._announcement),
                ],
              ),
        ),
      ),
    );
  }
}

/// Accessible range summary shown above the calendar grid.
class BeuiDateRangePickerSummary extends StatelessWidget {
  /// Creates the summary.
  const BeuiDateRangePickerSummary({super.key});
  @override
  Widget build(BuildContext context) {
    final state = _DateRangePickerScope.of(
      context,
      'BeuiDateRangePickerSummary',
    );
    final colors = BeuiColors.resolve(context);
    final value = state._value;
    final single = state._single;
    Widget column(String label, String text, {bool muted = false}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            label: label,
            excludeSemantics: true,
            child: Text(
              label.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                height: 16 / 11,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.55,
                color: colors.mutedForeground,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 14,
              height: 20 / 14,
              fontWeight: FontWeight.w500,
              color: muted ? colors.mutedForeground : colors.foreground,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: colors.muted.withValues(alpha: 0.3),
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          column(
            state._tr(single ? 'singleSummaryLabel' : 'startDate'),
            value == null
                ? state._tr('selectDate')
                : state._shortDate(value.from),
          ),
          if (!single) ...[
            const SizedBox(width: 8),
            Icon(
              LucideIcons.arrow_right,
              size: 14,
              color: colors.mutedForeground.withValues(alpha: 0.6),
            ),
            const SizedBox(width: 8),
            column(
              state._tr('endDate'),
              value?.to == null
                  ? state._tr('selectDate')
                  : state._shortDate(value!.to!),
              muted: value?.to == null,
            ),
          ],
        ],
      ),
    );
  }
}

/// Month/year navigation header with direct month and year choices.
class BeuiDateRangePickerHeader extends StatelessWidget {
  /// Creates the calendar header.
  const BeuiDateRangePickerHeader({super.key});
  @override
  Widget build(BuildContext context) {
    final state = _DateRangePickerScope.of(
      context,
      'BeuiDateRangePickerHeader',
    );
    final colors = BeuiColors.resolve(context);
    final view = state._view;
    final previousLabel = state._tr(
      view == _View.years
          ? 'previousYears'
          : view == _View.months
          ? 'previousYear'
          : 'previousMonth',
    );
    final nextLabel = state._tr(
      view == _View.years
          ? 'nextYears'
          : view == _View.months
          ? 'nextYear'
          : 'nextMonth',
    );
    final disabled = !state.widget.enabled;
    final month = _parseDate(state._month);
    final chevronTurn = math.pi;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Row(
              children: <Widget>[
                if (view != _View.years)
                  Flexible(
                    child: _HeaderPill(
                      label: state._tr('chooseMonth'),
                      focusNode: state._monthFocus,
                      expanded: view == _View.months,
                      enabled: !disabled,
                      onPressed: () => state._openChoices(_View.months),
                      foreground: colors.foreground,
                      tabular: false,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              _DateNames.month(state._material!, month.month),
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Transform.rotate(
                            angle: view == _View.months ? chevronTurn : 0,
                            child: Icon(
                              LucideIcons.chevron_down,
                              size: 12,
                              color: colors.mutedForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(width: 2),
                _HeaderPill(
                  label: state._tr('chooseYear'),
                  focusNode: state._yearFocus,
                  expanded: view == _View.years,
                  enabled: !disabled,
                  onPressed: () => state._openChoices(_View.years),
                  foreground: colors.mutedForeground,
                  tabular: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        view == _View.years
                            ? '${state._yearPage}–${state._yearPageEnd}'
                            : '${month.year}',
                      ),
                      const SizedBox(width: 6),
                      Transform.rotate(
                        angle: view == _View.years ? chevronTurn : 0,
                        child: Icon(
                          LucideIcons.chevron_down,
                          size: 12,
                          color: colors.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _HeaderIcon(
            label: previousLabel,
            enabled: !(disabled || state._previousBlocked),
            icon: LucideIcons.chevron_left,
            onPressed: () => state._page(-1),
          ),
          const SizedBox(width: 2),
          if (!(view == _View.years && state._nextBlocked))
            _HeaderIcon(
              label: nextLabel,
              enabled: !(disabled || state._nextBlocked),
              icon: LucideIcons.chevron_right,
              onPressed: () => state._page(1),
            ),
        ],
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({
    required this.label,
    required this.focusNode,
    required this.expanded,
    required this.enabled,
    required this.onPressed,
    required this.child,
    required this.foreground,
    required this.tabular,
  });
  final String label;
  final FocusNode focusNode;
  final bool expanded;
  final bool enabled;
  final VoidCallback onPressed;
  final Widget child;
  final Color foreground;
  final bool tabular;
  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return _PressTarget(
      label: label,
      focusNode: focusNode,
      expanded: expanded,
      enabled: enabled,
      onPressed: onPressed,
      ringRadius: 999,
      builder: (context, s) => Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: s.hovered ? colors.muted : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        // Hugs the text: an aligned box would take all the width it is offered.
        child: DefaultTextStyle.merge(
          style: TextStyle(
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w500,
            color: s.hovered && tabular ? colors.foreground : foreground,
            fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
          ),
          child: ExcludeSemantics(
            child: Center(widthFactor: 1, heightFactor: 1, child: child),
          ),
        ),
      ),
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.label,
    required this.enabled,
    required this.icon,
    required this.onPressed,
  });
  final String label;
  final bool enabled;
  final IconData icon;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return BeuiTooltip(
      content: Text(label),
      child: _PressTarget(
        label: label,
        enabled: enabled,
        onPressed: onPressed,
        ringRadius: 999,
        builder: (context, s) {
          final lit = s.hovered && enabled;
          return Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: lit ? colors.muted : Colors.transparent,
            ),
            child: ExcludeSemantics(
              child: Icon(
                icon,
                size: 16,
                color: lit
                    ? colors.foreground
                    : colors.mutedForeground.withValues(
                        alpha: enabled ? 1 : 0.3,
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Six-week date grid with roving focus and full calendar key navigation.
///
/// It also holds the month and year choices that replace the days.
class BeuiDateRangePickerGrid extends StatelessWidget {
  /// Creates a date grid.
  const BeuiDateRangePickerGrid({super.key});
  @override
  Widget build(BuildContext context) {
    final state = _DateRangePickerScope.of(context, 'BeuiDateRangePickerGrid');
    return _GridSwitcher(state: state);
  }
}

/// Changes between the days, the month choices and the year choices. The new
/// view slides in from the side the calendar moved toward, and the old one
/// leaves without taking focus or the screen reader with it.
class _GridSwitcher extends StatelessWidget {
  const _GridSwitcher({required this.state});
  final _BeuiDateRangePickerState state;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final viewKey = ValueKey<String>(
      state._view == _View.days
          ? 'days-${state._month}'
          : '${state._view.name}-'
                '${state._view == _View.years ? state._yearPage : _yearOf(state._month)}',
    );
    final current = state._view == _View.days
        ? _DayGrid(state: state, shownMonth: state._month)
        : _ChoiceGrid(
            key: ValueKey<String>('choices-${state._view.name}'),
            state: state,
            view: state._view,
            month: state._month,
            yearPage: state._yearPage,
          );
    // One node holds the keyboard for every month, so a month that is leaving
    // cannot take focus with it.
    return Focus(
      focusNode: state._gridFocus,
      canRequestFocus: state._view == _View.days,
      onKeyEvent: (node, event) => state._view == _View.days
          ? state._handleDateKey(event)
          : KeyEventResult.ignored,
      onFocusChange: state._setGridFocused,
      // The active day says it. From here it would be a stop without a name.
      includeSemantics: false,
      child: ClipRect(
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: reduce ? 100 : 180),
          reverseDuration: const Duration(milliseconds: 120),
          switchInCurve: beuiEaseOut,
          switchOutCurve: beuiEaseOut,
          layoutBuilder: (shown, previous) => Stack(
            alignment: Alignment.topCenter,
            children: <Widget>[
              for (final old in previous)
                Positioned(top: 0, left: 0, right: 0, child: old),
              ?shown,
            ],
          ),
          transitionBuilder: (child, animation) {
            final entering = child.key == viewKey;
            // The builder runs once per switch, so the slide reads the
            // animation on every frame here.
            final moving = AnimatedBuilder(
              animation: animation,
              child: child,
              builder: (context, child) {
                final v = animation.value;
                final dx = reduce
                    ? 0.0
                    : entering
                    ? state._direction * 12 * (1 - v)
                    : state._direction * -8 * (1 - v);
                return Transform.translate(offset: Offset(dx, 0), child: child);
              },
            );
            final fading = FadeTransition(opacity: animation, child: moving);
            // The same widgets either way: a leaving view that was built again
            // would lose its state part-way out.
            return ExcludeFocus(
              excluding: !entering,
              child: ExcludeSemantics(
                excluding: !entering,
                child: IgnorePointer(ignoring: !entering, child: fading),
              ),
            );
          },
          child: KeyedSubtree(key: viewKey, child: current),
        ),
      ),
    );
  }
}

class _DayGrid extends StatelessWidget {
  const _DayGrid({required this.state, required this.shownMonth});
  final _BeuiDateRangePickerState state;

  /// The month this grid was made for. The state moves on while it leaves.
  final String shownMonth;
  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final month = _parseDate(shownMonth);
    final firstWeekday = DateTime.utc(month.year, month.month, 1).weekday % 7;
    final days = DateTime.utc(month.year, month.month + 1, 0).day;
    final value = state._value;
    final shown = state._shownRange;
    final active = state._active;
    final focused = state._gridFocused && BeuiInputModality.keyboard.value;
    final weekdays = _DateNames.weekdays(state._material!);
    final help = state._tr('help');
    final monthYear = state._material!.formatMonthYear(month);

    Widget cell(int week, int weekday) {
      final index = week * 7 + weekday - firstWeekday + 1;
      if (index < 1 || index > days) return const SizedBox(height: 36);
      final date = _iso(DateTime.utc(month.year, month.month, index));
      final endpoint =
          value != null && (date == value.from || date == value.to);
      final ranged =
          shown != null &&
          date.compareTo(shown.from) >= 0 &&
          date.compareTo(shown.to ?? shown.from) <= 0;
      // Upstream: the band's ends are half cells, and a cell with no
      // neighbour in its row (the first or last of the month, or a row end)
      // counts as an edge.
      final previousEmpty = weekday == 0 || index == 1;
      final nextEmpty = weekday == 6 || index + 1 > days;
      final startEdge = shown != null && date == shown.from;
      final endEdge = shown != null && date == (shown.to ?? shown.from);
      return _DayCell(
        key: ValueKey<String>(date),
        date: date,
        day: index,
        label: state._fullDate(date),
        inRange: ranged,
        endpoint: endpoint,
        bandLeft: endpoint && (startEdge || previousEmpty) ? 0.5 : 0,
        bandRight: endpoint && (endEdge || nextEmpty) ? 0.5 : 0,
        roundLeft: ranged && (weekday == 0 || startEdge),
        roundRight: ranged && (weekday == 6 || endEdge || shown.to == null),
        today: date == state._today,
        disabled: state._unavailable(date),
        selected:
            value != null &&
            date.compareTo(value.from) >= 0 &&
            date.compareTo(value.to ?? value.from) <= 0,
        focused: focused && active == date,
        active: active == date,
        hasFocus: state._gridFocused && active == date,
        onPressed: () {
          state._gridFocus.requestFocus();
          state._selectDate(date);
        },
        onPreview: () => state._previewDate(date),
      );
    }

    return Semantics(
      container: true,
      label: monthYear,
      hint: help,
      // With no day to choose, the grid itself is the stop.
      focusable: active == null && state._view == _View.days,
      focused: active == null && state._view == _View.days
          ? state._gridFocused
          : null,
      child: MouseRegion(
        onExit: (_) => state._clearPreview(),
        child: Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 24),
                child: Row(
                  children: <Widget>[
                    for (final day in weekdays)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Center(
                            heightFactor: 1,
                            child: ExcludeSemantics(
                              child: Text(
                                day,
                                softWrap: false,
                                style: TextStyle(
                                  fontSize: 11,
                                  height: 16 / 11,
                                  fontWeight: FontWeight.w500,
                                  color: colors.mutedForeground,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              for (var week = 0; week < 6; week++)
                Row(
                  children: <Widget>[
                    for (var weekday = 0; weekday < 7; weekday++)
                      Expanded(child: cell(week, weekday)),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayCell extends StatefulWidget {
  const _DayCell({
    required this.date,
    required this.day,
    required this.label,
    required this.inRange,
    required this.endpoint,
    required this.bandLeft,
    required this.bandRight,
    required this.roundLeft,
    required this.roundRight,
    required this.today,
    required this.disabled,
    required this.selected,
    required this.focused,
    required this.active,
    required this.hasFocus,
    required this.onPressed,
    required this.onPreview,
    super.key,
  });
  final String date;
  final int day;
  final String label;
  final bool inRange;
  final bool endpoint;
  final double bandLeft;
  final double bandRight;
  final bool roundLeft;
  final bool roundRight;
  final bool today;
  final bool disabled;
  final bool selected;

  /// Whether the ring is drawn.
  final bool focused;

  /// Whether this is the grid's tab stop.
  final bool active;

  /// Whether it holds focus, from the keyboard or not.
  final bool hasFocus;
  final VoidCallback onPressed;
  final VoidCallback onPreview;
  @override
  State<_DayCell> createState() => _DayCellState();
}

class _DayCellState extends State<_DayCell> {
  bool _hovered = false;
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final disabled = widget.disabled;
    final inRange = widget.inRange;
    final endpoint = widget.endpoint;
    final bandWidth = 1 - widget.bandLeft - widget.bandRight;
    final bandAlign = bandWidth >= 1
        ? -1.0
        : 2 * widget.bandLeft / (1 - bandWidth) - 1;
    final ink = endpoint
        ? colors.primaryForeground
        : disabled
        ? colors.foreground.withValues(alpha: 0.3)
        : colors.foreground;
    return Semantics(
      button: true,
      enabled: !disabled,
      selected: widget.selected,
      focusable: widget.active,
      focused: widget.active ? widget.hasFocus : null,
      label: widget.label,
      excludeSemantics: true,
      onTap: disabled ? null : widget.onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: SizedBox(
          height: 32,
          child: MouseRegion(
            onEnter: (_) {
              setState(() => _hovered = true);
              widget.onPreview();
            },
            onExit: (_) => setState(() => _hovered = false),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: <Widget>[
                if (inRange && bandWidth > 0)
                  Positioned.fill(
                    child: Align(
                      alignment: AlignmentDirectional(bandAlign, 0),
                      child: FractionallySizedBox(
                        widthFactor: bandWidth,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadiusDirectional.horizontal(
                              start: Radius.circular(widget.roundLeft ? 16 : 0),
                              end: Radius.circular(widget.roundRight ? 16 : 0),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                GestureDetector(
                  onTapDown: disabled
                      ? null
                      : (_) => setState(() => _pressed = true),
                  onTapUp: disabled
                      ? null
                      : (_) => setState(() => _pressed = false),
                  onTapCancel: () => setState(() => _pressed = false),
                  onTap: disabled ? null : widget.onPressed,
                  child: SingleMotionBuilder(
                    value: _pressed && !reduce && !disabled ? 0.9 : 1,
                    motion: motionFor(
                      context,
                      beuiSpringPress,
                      isMovement: true,
                    ),
                    builder: (context, scale, child) =>
                        Transform.scale(scale: scale, child: child),
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: <Widget>[
                        Container(
                          width: 32,
                          height: 32,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: endpoint
                                ? colors.primary
                                : (_hovered && !disabled && !inRange)
                                ? colors.muted
                                : null,
                          ),
                          child: ExcludeSemantics(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${widget.day}',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 16 / 12,
                                  color: ink,
                                  fontWeight: endpoint || widget.today
                                      ? FontWeight.w500
                                      : FontWeight.w400,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (widget.today && !endpoint)
                          Positioned(
                            bottom: 4,
                            child: Container(
                              width: 3,
                              height: 3,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: ink,
                              ),
                            ),
                          ),
                        if (widget.focused)
                          Positioned(
                            left: -4,
                            top: -4,
                            right: -4,
                            bottom: -4,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.mutedForeground,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Choice {
  const _Choice({
    required this.id,
    required this.label,
    required this.short,
    required this.disabled,
  });
  final String id;
  final String label;
  final String short;
  final bool disabled;
}

/// The month or year grid that replaces the days while choosing.
class _ChoiceGrid extends StatefulWidget {
  const _ChoiceGrid({
    required this.state,
    required this.view,
    required this.month,
    required this.yearPage,
    super.key,
  });
  final _BeuiDateRangePickerState state;

  /// What this grid was made for. The state moves on while it leaves.
  final _View view;
  final String month;
  final int yearPage;
  @override
  State<_ChoiceGrid> createState() => _ChoiceGridState();
}

class _ChoiceGridState extends State<_ChoiceGrid> {
  final Map<String, FocusNode> _nodes = {};
  String? _cursor;

  int get _yearEnd => math.min(widget.yearPage + 11, widget.state._maxYear);

  FocusNode _node(String id) =>
      _nodes.putIfAbsent(id, () => FocusNode(debugLabel: 'choice $id'));

  @override
  void initState() {
    super.initState();
    if (widget.state._focusChoices) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final id = _activeId();
        if (id != null) _node(id).requestFocus();
      });
    }
  }

  @override
  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  List<_Choice> _choices() {
    final state = widget.state;
    if (widget.view == _View.months) {
      final year = _yearOf(widget.month).toString().padLeft(4, '0');
      return List<_Choice>.generate(12, (index) {
        final id = '$year-${(index + 1).toString().padLeft(2, '0')}-01';
        final name = _DateNames.month(state._material!, index + 1);
        return _Choice(
          id: id,
          label: name,
          // Three columns leave a long name no room in its pill.
          short: _DateNames.shortMonth(state._material!, index + 1),
          disabled:
              !state.widget.enabled ||
              (state.widget.min != null &&
                  id.compareTo(_monthOf(state.widget.min!)) < 0) ||
              (state.widget.max != null &&
                  id.compareTo(_monthOf(state.widget.max!)) > 0),
        );
      });
    }
    return List<_Choice>.generate(math.max(0, _yearEnd - widget.yearPage + 1), (
      index,
    ) {
      final year = widget.yearPage + index;
      return _Choice(
        id: '$year',
        label: '$year',
        short: '$year',
        disabled:
            !state.widget.enabled ||
            year < state._minYear ||
            year > state._maxYear,
      );
    });
  }

  String _selectedId() {
    return widget.view == _View.months
        ? widget.month
        : '${_yearOf(widget.month)}';
  }

  String? _activeId() {
    final enabled = _choices().where((c) => !c.disabled).toList();
    for (final c in enabled) {
      if (c.id == _cursor) return c.id;
    }
    final selected = _selectedId();
    for (final c in enabled) {
      if (c.id == selected) return c.id;
    }
    return enabled.isEmpty ? null : enabled.first.id;
  }

  void _select(String id) {
    final state = widget.state;
    state._goToMonth(
      widget.view == _View.months
          ? id
          : '${id.padLeft(4, '0')}-${widget.month.substring(5, 7)}-01',
    );
  }

  KeyEventResult _onKey(int index, List<_Choice> choices, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      widget.state._closeChoices();
      return KeyEventResult.handled;
    }
    int? target;
    var step = 1;
    if (key == LogicalKeyboardKey.arrowLeft) {
      target = index - 1;
      step = -1;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      target = index + 1;
      step = 1;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      target = index - 3;
      step = -1;
    } else if (key == LogicalKeyboardKey.arrowDown) {
      target = index + 3;
      step = 1;
    } else if (key == LogicalKeyboardKey.home) {
      target = 0;
      step = 1;
    } else if (key == LogicalKeyboardKey.end) {
      target = choices.length - 1;
      step = -1;
    }
    if (target == null) return KeyEventResult.ignored;
    // Arrow keys and Home and End skip disabled choices, as the source does.
    var t = target;
    while (t >= 0 && t < choices.length && choices[t].disabled) {
      t += step;
    }
    if (t >= 0 && t < choices.length) {
      setState(() => _cursor = choices[t].id);
      _node(choices[t].id).requestFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final choices = _choices();
    final active = _activeId();
    final selected = _selectedId();
    final label = widget.view == _View.months
        ? state._tr('monthChoices', {'year': '${_yearOf(widget.month)}'})
        : state._tr('yearChoices', {
            'start': '${widget.yearPage}',
            'end': '$_yearEnd',
          });
    final rows = <Widget>[];
    for (var row = 0; row * 3 < choices.length; row++) {
      final cells = <Widget>[];
      for (var col = 0; col < 3; col++) {
        final index = row * 3 + col;
        cells.add(
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: col == 0 ? 0 : 8),
              child: index < choices.length
                  ? _choiceCell(
                      colors,
                      choices,
                      index,
                      active: active,
                      selected: selected,
                      reduce: reduce,
                    )
                  : const SizedBox(height: 52),
            ),
          ),
        );
      }
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
      rows.add(Row(children: cells));
    }
    return Semantics(
      container: true,
      label: label,
      explicitChildNodes: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 244),
        child: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          ),
        ),
      ),
    );
  }

  Widget _choiceCell(
    BeuiColors colors,
    List<_Choice> choices,
    int index, {
    required String? active,
    required String selected,
    required bool reduce,
  }) {
    final choice = choices[index];
    final isSelected = choice.id == selected;
    final fade = choice.disabled ? 0.25 : 1.0;
    final cell = _PressTarget(
      label: choice.label,
      focusNode: _node(choice.id),
      skipTraversal: choice.id != active,
      toggled: isSelected,
      enabled: !choice.disabled,
      onKey: (node, event) => _onKey(index, choices, event),
      onFocusChange: (focused) {
        if (focused) setState(() => _cursor = choice.id);
      },
      onPressed: () => _select(choice.id),
      pressScale: reduce ? 1 : 0.96,
      minHeight: 52,
      builder: (context, s) => Center(
        heightFactor: 1,
        child: BeuiFocusRing(
          focused: s.focusVisible,
          borderRadius: BorderRadius.circular(999),
          color: colors.mutedForeground,
          child: Container(
            constraints: const BoxConstraints(minWidth: 56, minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: isSelected
                  ? colors.primary.withValues(alpha: fade)
                  : (s.hovered ? colors.muted : null),
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                choice.short,
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
                  color: isSelected
                      ? colors.primaryForeground
                      : colors.foreground.withValues(alpha: fade),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return cell;
  }
}

/// Footer containing selection status, clear control, and configured presets.
class BeuiDateRangePickerFooter extends StatelessWidget {
  /// Creates the footer.
  const BeuiDateRangePickerFooter({super.key});
  @override
  Widget build(BuildContext context) {
    final state = _DateRangePickerScope.of(
      context,
      'BeuiDateRangePickerFooter',
    );
    final colors = BeuiColors.resolve(context);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(child: BeuiDateRangePickerSelection()),
              const BeuiDateRangePickerClear(),
            ],
          ),
          if (state.widget.presets.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: BeuiDateRangePickerPresets(),
            ),
        ],
      ),
    );
  }
}

/// Selection status text for the footer or a custom calendar composition.
class BeuiDateRangePickerSelection extends StatelessWidget {
  /// Creates the selection status.
  const BeuiDateRangePickerSelection({this.child, super.key});

  /// Optional custom status content.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    if (child != null) return child!;
    final state = _DateRangePickerScope.of(
      context,
      'BeuiDateRangePickerSelection',
    );
    if (state._single) return const SizedBox.shrink();
    final value = state._value;
    final days = value?.to == null
        ? null
        : _parseDate(value!.to!).difference(_parseDate(value.from)).inDays + 1;
    final text = days != null
        ? state._tr(days == 1 ? 'daySelected' : 'daysSelected', {'count': days})
        : value == null
        ? state._tr('chooseStartDate')
        : state._tr('chooseEndDate');
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        height: 16 / 12,
        color: BeuiColors.resolve(context).mutedForeground,
      ),
    );
  }
}

/// Configured quick-select ranges for a custom calendar composition.
class BeuiDateRangePickerPresets extends StatelessWidget {
  /// Creates the preset collection.
  const BeuiDateRangePickerPresets({this.children, super.key});

  /// Optional replacement preset buttons.
  final List<Widget>? children;

  @override
  Widget build(BuildContext context) {
    final state = _DateRangePickerScope.of(
      context,
      'BeuiDateRangePickerPresets',
    );
    final buttons =
        children ??
        state.widget.presets
            .map((preset) => BeuiDateRangePickerPreset(preset: preset))
            .toList();
    if (buttons.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: buttons,
    );
  }
}

/// Clears the currently selected range.
class BeuiDateRangePickerClear extends StatelessWidget {
  /// Creates the clear button.
  const BeuiDateRangePickerClear({this.child, super.key});

  /// Optional replacement label.
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final state = _DateRangePickerScope.of(context, 'BeuiDateRangePickerClear');
    final colors = BeuiColors.resolve(context);
    final enabled = state.widget.enabled && state._value != null;
    return _PressTarget(
      label: state._tr(state._single ? 'singleClearLabel' : 'clearLabel'),
      enabled: enabled,
      onPressed: state._clear,
      ringRadius: 999,
      builder: (context, s) {
        final lit = s.hovered && enabled;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: lit ? colors.muted : Colors.transparent,
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              color: lit
                  ? colors.foreground
                  : colors.mutedForeground.withValues(alpha: enabled ? 1 : 0.3),
            ),
            child: ExcludeSemantics(child: child ?? Text(state._tr('clear'))),
          ),
        );
      },
    );
  }
}

/// Selects one configured date-range preset.
class BeuiDateRangePickerPreset extends StatelessWidget {
  /// Creates a preset button.
  const BeuiDateRangePickerPreset({
    required this.preset,
    this.child,
    super.key,
  });

  /// Range and accessible label for this preset.
  final BeuiDateRangePreset preset;

  /// Optional custom button content.
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final state = _DateRangePickerScope.of(
      context,
      'BeuiDateRangePickerPreset',
    );
    final colors = BeuiColors.resolve(context);
    final selected = state._isSelectedPreset(preset.value);
    final enabled = state.widget.enabled && state._rangeAvailable(preset.value);
    return _PressTarget(
      label: preset.label,
      toggled: selected,
      enabled: enabled,
      onPressed: () => state._selectPreset(preset),
      ringRadius: 999,
      builder: (context, s) {
        final lit = s.hovered && enabled;
        final background = selected
            ? colors.primary
            : lit
            ? colors.muted
            : colors.muted.withValues(alpha: 0.6);
        final ink = selected
            ? colors.primaryForeground
            : lit
            ? colors.foreground
            : colors.mutedForeground;
        return Container(
          constraints: const BoxConstraints(minHeight: 28),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: enabled ? background : background.withValues(alpha: 0.4),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w500,
              color: enabled ? ink : ink.withValues(alpha: 0.4),
            ),
            child: ExcludeSemantics(
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: child ?? Text(preset.label),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Button that opens the date-range popover.
class BeuiDateRangePickerTrigger extends StatelessWidget {
  /// Creates the trigger.
  const BeuiDateRangePickerTrigger({this.placeholder, this.child, super.key});

  /// Text shown when there is no selected range. Null uses the translated
  /// placeholder.
  final String? placeholder;

  /// Optional custom trigger contents.
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final state = _DateRangePickerScope.of(
      context,
      'BeuiDateRangePickerTrigger',
    );
    final colors = BeuiColors.resolve(context);
    final value = state._value;
    final material = state._material!;
    final sameYear =
        value?.to != null &&
        value!.from.substring(0, 4) == value.to!.substring(0, 4);
    final summary = value == null
        ? (placeholder ??
              state._tr(state._single ? 'singlePlaceholder' : 'placeholder'))
        : state._single
        ? state._shortDate(value.from)
        : '${sameYear ? material.formatShortMonthDay(_parseDate(value.from)) : state._shortDate(value.from)} – ${value.to == null ? state._tr('selectEnd') : state._shortDate(value.to!)}';
    final enabled = state.widget.enabled;
    return _PressTarget(
      label: state._tr('triggerLabel', {
        'label': state._label,
        'summary': summary,
      }),
      expanded: state._isOpen,
      enabled: enabled,
      focusNode: state._triggerFocus,
      ringRadius: 999,
      onPressed: () => state._setOpen(!state._isOpen),
      builder: (context, s) => BeuiClipResizeFrame(
        horizontal: true,
        radius: 999,
        surface: s.hovered && enabled
            ? Color.alphaBlend(
                colors.muted.withValues(alpha: 0.4),
                colors.background,
              )
            : colors.background,
        // The frame's 1px border takes the other 2px of the 40px trigger.
        child: Container(
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: 14,
              height: 20 / 14,
              fontWeight: FontWeight.w500,
              color: enabled
                  ? colors.foreground
                  : colors.foreground.withValues(alpha: 0.4),
            ),
            child: ExcludeSemantics(
              child:
                  child ??
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        LucideIcons.calendar_days,
                        size: 15,
                        color: colors.mutedForeground,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          summary,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Transform.rotate(
                        angle: state._isOpen ? math.pi : 0,
                        child: Icon(
                          LucideIcons.chevron_down,
                          size: 13,
                          color: colors.mutedForeground,
                        ),
                      ),
                    ],
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating panel part for a trigger-based date-range picker.
class BeuiDateRangePickerContent extends StatelessWidget {
  /// Creates the popover content.
  const BeuiDateRangePickerContent({
    required this.child,
    this.autoFocus = true,
    this.side = BeuiDateRangePickerSide.bottom,
    this.align = BeuiDateRangePickerAlignment.start,
    this.sideOffset = 8,
    this.radius = 16,
    this.shadow = false,
    this.onOpenAutoFocus,
    super.key,
  });

  /// Content, usually a [BeuiDateRangePickerCalendar].
  final Widget child;

  /// Focus the active date after the panel opens. Defaults to true.
  final bool autoFocus;

  /// Which side of the trigger holds the panel.
  final BeuiDateRangePickerSide side;

  /// Horizontal alignment against the trigger.
  final BeuiDateRangePickerAlignment align;

  /// Gap between trigger and panel, in logical pixels.
  final double sideOffset;

  /// Corner radius of the floating surface.
  final double radius;

  /// Whether the floating surface has elevation. Defaults to false, as the
  /// source's date panel.
  final bool shadow;

  /// Called after the panel opens and its active date is focused.
  final ValueChanged<FocusNode>? onOpenAutoFocus;

  @override
  Widget build(BuildContext context) => child;
}

/// Marks what is inside the floating panel, which draws its own border.
class _InPanel extends InheritedWidget {
  const _InPanel({required super.child});
  @override
  bool updateShouldNotify(_InPanel oldWidget) => false;
}

/// The floating panel, growing out of its trigger's corner.
class _DatePanel extends StatelessWidget {
  const _DatePanel({
    required this.animation,
    required this.triggerKey,
    required this.focusNode,
    required this.panel,
  });
  final Animation<double> animation;
  final GlobalKey triggerKey;
  final FocusNode focusNode;
  final BeuiDateRangePickerContent panel;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final end = panel.align == BeuiDateRangePickerAlignment.end;
    final right = end != (Directionality.of(context) == TextDirection.rtl);
    final content = _InPanel(
      child: SizedBox(
        width: math.min(320, screen.width - 24),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Focus(
            focusNode: focusNode,
            includeSemantics: false,
            child: panel.child,
          ),
        ),
      ),
    );
    return BeuiAnchoredPanel(
      anchorKey: triggerKey,
      below: panel.side == BeuiDateRangePickerSide.bottom,
      right: right,
      gap: panel.sideOffset,
      builder: (context, spot) => AnimatedBuilder(
        animation: animation,
        child: content,
        builder: (context, child) => BeuiCornerMorph(
          animation: animation,
          corner: Alignment(right ? 1 : -1, spot.above ? 1 : -1),
          radius: panel.radius,
          shadow: panel.shadow,
          // On phones the whole calendar fades in, so the growing clip never
          // hides a control under a finger.
          clip: screen.width >= 640,
          child: child!,
        ),
      ),
    );
  }
}

/// Convenience trigger + popover composition.
class BeuiDateRangePickerDropdown extends StatelessWidget {
  /// Creates a dropdown date-range picker.
  const BeuiDateRangePickerDropdown({
    this.placeholder,
    this.showSummary = false,
    this.autoFocus = true,
    this.mode = BeuiDateRangePickerMode.range,
    this.value,
    this.defaultValue,
    this.onChanged,
    this.defaultMonth,
    this.min,
    this.max,
    this.isDateDisabled,
    this.label,
    this.presets = const <BeuiDateRangePreset>[],
    this.locale,
    this.enabled = true,
    this.closeOnSelect = false,
    this.open,
    this.defaultOpen = false,
    this.onOpenChanged,
    this.labels,
    super.key,
  });

  /// Empty-state trigger label. Null uses the translated placeholder.
  final String? placeholder;

  /// Whether the calendar includes a start/end summary.
  final bool showSummary;

  /// Focus the active date when the dropdown opens.
  final bool autoFocus;

  /// Whether the picker chooses a range or a single day.
  final BeuiDateRangePickerMode mode;

  /// Controlled date range.
  final BeuiDateRange? value;

  /// Initial uncontrolled date range.
  final BeuiDateRange? defaultValue;

  /// Selection callback.
  final ValueChanged<BeuiDateRange?>? onChanged;

  /// Initial visible calendar month.
  final String? defaultMonth;

  /// Earliest allowed date.
  final String? min;

  /// Latest allowed date.
  final String? max;

  /// Returns true for dates unavailable to selection.
  final bool Function(String date)? isDateDisabled;

  /// Accessible picker label. Null uses the translated default.
  final String? label;

  /// Quick selection options.
  final List<BeuiDateRangePreset> presets;

  /// BCP 47 locale for the Material date formats. Null uses the ambient one.
  final String? locale;

  /// Whether the trigger and calendar are enabled.
  final bool enabled;

  /// Close the popover after a full range, a single day or a preset.
  final bool closeOnSelect;

  /// Controlled popover state.
  final bool? open;

  /// Initial popover state when uncontrolled.
  final bool defaultOpen;

  /// Called when the popover opens or closes.
  final ValueChanged<bool>? onOpenChanged;

  /// Overrides any built-in English string. See [BeuiDateRangePicker.labels].
  final BeuiMessages? labels;

  @override
  Widget build(BuildContext context) => BeuiDateRangePicker(
    mode: mode,
    value: value,
    defaultValue: defaultValue,
    onChanged: onChanged,
    defaultMonth: defaultMonth,
    min: min,
    max: max,
    isDateDisabled: isDateDisabled,
    label: label,
    presets: presets,
    locale: locale,
    enabled: enabled,
    closeOnSelect: closeOnSelect,
    open: open,
    defaultOpen: defaultOpen,
    onOpenChanged: onOpenChanged,
    showSummary: showSummary,
    autoFocus: autoFocus,
    labels: labels,
    children: <Widget>[
      BeuiDateRangePickerTrigger(placeholder: placeholder),
      BeuiDateRangePickerContent(
        autoFocus: autoFocus,
        child: BeuiDateRangePickerCalendar(showSummary: showSummary),
      ),
    ],
  );
}

/// A pressable control with hover, a focus ring, and one button semantics
/// node named [label]. Unlike the shared press target, its disabled look is
/// the caller's to draw, so each control keeps the source's own opacity.
class _PressTarget extends StatefulWidget {
  const _PressTarget({
    required this.label,
    required this.builder,
    required this.enabled,
    this.onPressed,
    this.focusNode,
    this.expanded,
    this.toggled,
    this.skipTraversal = false,
    this.onKey,
    this.onFocusChange,
    this.pressScale = 1,
    this.ringRadius,
    this.minHeight = 0,
  });
  final String label;
  final Widget Function(BuildContext, ({bool hovered, bool focusVisible}))
  builder;
  final bool enabled;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final bool? expanded;
  final bool? toggled;
  final bool skipTraversal;
  final KeyEventResult Function(FocusNode, KeyEvent)? onKey;
  final ValueChanged<bool>? onFocusChange;
  final double pressScale;
  final double? ringRadius;
  final double minHeight;
  @override
  State<_PressTarget> createState() => _PressTargetState();
}

class _PressTargetState extends State<_PressTarget> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;
  FocusNode? _ownNode;

  FocusNode get _node =>
      widget.focusNode ?? (_ownNode ??= FocusNode(debugLabel: 'date press'));

  @override
  void dispose() {
    _ownNode?.dispose();
    super.dispose();
  }

  void _activate() {
    if (widget.enabled) widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final live = widget.enabled;
    final focusVisible = _focused && BeuiInputModality.keyboard.value;
    Widget visual = widget.builder(context, (
      hovered: _hovered && live,
      focusVisible: focusVisible,
    ));
    if (widget.ringRadius != null) {
      visual = BeuiFocusRing(
        focused: focusVisible,
        borderRadius: BorderRadius.circular(widget.ringRadius!),
        child: visual,
      );
    }
    if (widget.pressScale != 1) {
      visual = SingleMotionBuilder(
        value: _pressed && live && !reduce ? widget.pressScale : 1,
        motion: motionFor(context, beuiSpringPress, isMovement: true),
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: visual,
      );
    }
    if (widget.minHeight > 0) {
      visual = ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.minHeight),
        child: visual,
      );
    }
    return Semantics(
      container: true,
      button: true,
      enabled: live,
      toggled: widget.toggled,
      expanded: widget.expanded,
      label: widget.label,
      focusable: live,
      focused: live ? _focused : null,
      // Not on iOS, as in Focus itself (flutter/flutter#150030).
      onFocus: live && defaultTargetPlatform != TargetPlatform.iOS
          ? _node.requestFocus
          : null,
      onTap: live ? _activate : null,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: live ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Focus(
          focusNode: _node,
          canRequestFocus: live,
          skipTraversal: widget.skipTraversal,
          onFocusChange: (value) {
            if (mounted) setState(() => _focused = value);
            widget.onFocusChange?.call(value);
          },
          onKeyEvent: (node, event) {
            final handled = widget.onKey?.call(node, event);
            if (handled != null && handled != KeyEventResult.ignored) {
              return handled;
            }
            if (!live || event is! KeyDownEvent) return KeyEventResult.ignored;
            final key = event.logicalKey;
            if (key == LogicalKeyboardKey.enter ||
                key == LogicalKeyboardKey.space) {
              _activate();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Listener(
            onPointerDown: (_) {
              if (live && mounted) setState(() => _pressed = true);
            },
            onPointerUp: (_) {
              if (mounted) setState(() => _pressed = false);
            },
            onPointerCancel: (_) {
              if (mounted) setState(() => _pressed = false);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _activate,
              child: visual,
            ),
          ),
        ),
      ),
    );
  }
}

DateTime _parseDate(String date) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)) {
    throw FormatException('Invalid calendar date: $date. Use YYYY-MM-DD.');
  }
  final parts = date.split('-').map(int.parse).toList();
  final value = DateTime.utc(parts[0], parts[1], parts[2]);
  if (value.year != parts[0] ||
      value.month != parts[1] ||
      value.day != parts[2]) {
    throw FormatException('Invalid calendar date: $date. Use YYYY-MM-DD.');
  }
  return value;
}

String _iso(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String _monthOf(String date) => '${date.substring(0, 7)}-01';
int _yearOf(String date) => int.parse(date.substring(0, 4));
String _addDays(String date, int days) =>
    _iso(_parseDate(date).add(Duration(milliseconds: days * _dayMs)));
String _shiftMonth(String date, int delta) {
  final base = _parseDate(date);
  final target = DateTime.utc(base.year, base.month + delta, 1);
  final last = DateTime.utc(target.year, target.month + 1, 0).day;
  return _iso(DateTime.utc(target.year, target.month, base.day.clamp(1, last)));
}

BeuiDateRange _orderedRange(String a, String b) => a.compareTo(b) <= 0
    ? BeuiDateRange(from: a, to: b)
    : BeuiDateRange(from: b, to: a);

List<String> _daysIn(String month) {
  final first = _parseDate(month);
  final count = DateTime.utc(first.year, first.month + 1, 0).day;
  return [
    for (var i = 0; i < count; i++)
      _iso(DateTime.utc(first.year, first.month, i + 1)),
  ];
}

/// Month and weekday names in the app's language, taken out of the dates
/// Material formats: it has no names of its own, and the package does not
/// depend on `intl`.
abstract final class _DateNames {
  static final RegExp _digits = RegExp(r'\p{Nd}+', unicode: true);
  // What is left around a month once its year or day is gone: separators, and
  // the words that joined them ("enero de", "январь г.", "年1月").
  static final RegExp _before = RegExp(
    r'^(?:[\s.,/،-]|年|년|m\.\s|de\s|d[’\x27])+',
  );
  static final RegExp _after = RegExp(
    r'(?:[\s,/،-]|\s\.|\sde|\sdel|\sг\.?|\snăm)+$',
  );

  static String _clean(String text) =>
      text.replaceFirst(_before, '').replaceFirst(_after, '');

  /// The full name of [month], 1 for January.
  static String month(MaterialLocalizations material, int month) {
    final date = DateTime.utc(2026, month, 27);
    final full = material.formatMonthYear(date);
    final name = _clean(full.replaceFirst(material.formatYear(date), ''));
    return name.isEmpty ? full : name;
  }

  /// The short name of [month], or its full name where there is none.
  static String shortMonth(MaterialLocalizations material, int month) {
    final full = _DateNames.month(material, month);
    if (full.contains(_digits)) return full;
    final date = DateTime.utc(2026, month, 27);
    final name = _clean(
      material.formatShortMonthDay(date).replaceAll(_digits, ''),
    );
    return name.isEmpty || name.length > full.length ? full : name;
  }

  /// Seven column headings, Sunday first. Languages whose dates do not start
  /// with the weekday get its letter.
  static List<String> weekdays(MaterialLocalizations material) {
    final start = RegExp(r'^[^\p{Nd}\s,،]+', unicode: true);
    final names = [
      for (var day = 4; day < 11; day++)
        // 2026-01-04 was a Sunday.
        start
                .stringMatch(
                  material.formatMediumDate(DateTime.utc(2026, 1, day)),
                )
                ?.trim() ??
            '',
    ];
    return names.contains('') || names.toSet().length < 7
        ? material.narrowWeekdays
        : names;
  }
}
