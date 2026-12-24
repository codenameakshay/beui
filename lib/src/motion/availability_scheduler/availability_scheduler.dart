import 'package:flutter/material.dart';

import '../../locale/beui_locale.dart';
import '../../theme/beui_colors.dart';
import 'day_row.dart';
import 'types.dart';

export 'types.dart'
    show
        BeuiDayAvailability,
        BeuiDayKey,
        BeuiTimeRange,
        BeuiWeekAvailability,
        beuiDefaultWeek;

/// English strings for [BeuiAvailabilityScheduler]. Override per instance with
/// `labels`, or app-wide with `BeuiLocaleProvider`.
///
/// Namespace `availabilityScheduler`, the same keys as the source's
/// `availabilitySchedulerMessages`. `{day}` is the weekday's name.
const Map<String, String> beuiAvailabilitySchedulerMessages = {
  'toggleDay': 'Toggle {day} availability',
  'unavailable': 'Unavailable',
  'addTime': 'Add time',
  'addRange': 'Add time range to {day}',
  'remove': 'Remove',
  'removeRange': 'Remove time range',
  'copyTimes': 'Copy times',
  'copyDay': 'Copy {day} hours to other days',
  'copyTo': 'Copy times to',
  'everyDay': 'Every day',
  'apply': 'Apply',
};

/// A weekly availability scheduler — the Flutter port of beUI's
/// `availability-scheduler` block.
///
/// Seven [DayRow]s (Monday → Sunday) separated by hairline dividers: each has a
/// [BeuiSwitch] enable toggle, editable `start – end` time ranges with
/// spring-animated add/remove ([beuiSpringLayout]), a per-day add button, and a
/// `CopyMenu` that copies a day's hours to any other days. The row and range
/// reflow, the time-select dropdown, the copy popover, and the icon-button press
/// feedback all match the source's springs and timings; the overlay surfaces
/// (time-select, copy-menu) render through the shared [BeuiOverlay] foundation.
///
/// **Controlled + uncontrolled**, mirroring the source: pass [value] +
/// [onChanged] to control it, or seed it with [defaultValue] (defaulting to
/// [beuiDefaultWeek]) and read edits through [onChanged]. [step] sets the
/// dropdown granularity in minutes (default 30 → 48 options).
///
/// Weekday names and clock times follow the app's locale, through the
/// `MaterialLocalizations` in scope. A time range's start and end always stay
/// on the same day with start before end, and new ranges get ids that no saved
/// value already holds.
///
/// Reduced motion drops the movement (row/range offset+blur, panel scale) and
/// keeps opacity/colour transitions, via each part's own resolver.
class BeuiAvailabilityScheduler extends StatefulWidget {
  /// Creates an availability scheduler.
  const BeuiAvailabilityScheduler({
    this.value,
    this.defaultValue,
    this.onChanged,
    this.step = 30,
    this.labels,
    super.key,
  });

  /// Controlled week. When non-null the widget renders this and never mutates
  /// its own copy; drive updates through [onChanged]. Going back to null
  /// restarts the uncontrolled week from [defaultValue].
  final BeuiWeekAvailability? value;

  /// Uncontrolled initial week (used only when [value] is null). Defaults to
  /// [beuiDefaultWeek].
  final BeuiWeekAvailability? defaultValue;

  /// Called with the full new week on every edit.
  final ValueChanged<BeuiWeekAvailability>? onChanged;

  /// Minutes between selectable times (source `step`, default 30).
  final int step;

  /// Overrides any built-in string (see [beuiAvailabilitySchedulerMessages]).
  final BeuiMessages? labels;

  @override
  State<BeuiAvailabilityScheduler> createState() =>
      _BeuiAvailabilitySchedulerState();
}

class _BeuiAvailabilitySchedulerState extends State<BeuiAvailabilityScheduler> {
  late BeuiWeekAvailability _internal;
  int _copyCounter = 0;

  // What the clock and the weekday names were built for. The options are
  // rebuilt only when one of these changes.
  Object? _formatKey;
  List<BeuiTimeOption> _options = const [];
  List<String> _dayNames = const [];
  String Function(String value) _timeLabel = label12;

  bool get _controlled => widget.value != null;
  BeuiWeekAvailability get _week => widget.value ?? _internal;

  @override
  void initState() {
    super.initState();
    _internal = _cloneWeek(widget.defaultValue ?? beuiDefaultWeek());
  }

  @override
  void didUpdateWidget(BeuiAvailabilityScheduler old) {
    super.didUpdateWidget(old);
    // A controlled value that goes back to null clears what was held for it:
    // the uncontrolled week starts again from the defaults.
    if (old.value != null && widget.value == null) {
      _internal = _cloneWeek(widget.defaultValue ?? beuiDefaultWeek());
    }
  }

  BeuiWeekAvailability _cloneWeek(BeuiWeekAvailability w) => {
    for (final e in w.entries)
      e.key: BeuiDayAvailability(
        enabled: e.value.enabled,
        ranges: List<BeuiTimeRange>.of(e.value.ranges),
      ),
  };

  void _commit(BeuiWeekAvailability next) {
    if (!_controlled) setState(() => _internal = next);
    widget.onChanged?.call(next);
  }

  void _setDay(BeuiDayKey day, BeuiDayAvailability next) {
    _commit(Map<BeuiDayKey, BeuiDayAvailability>.of(_week)..[day] = next);
  }

  /// A copied range's id, skipping any id the week already holds.
  String _copyId(BeuiDayKey day, Set<String> taken) {
    var id = '${day.name}-c${_copyCounter++}';
    while (!taken.add(id)) {
      id = '${day.name}-c${_copyCounter++}';
    }
    return id;
  }

  void _copyDay(BeuiDayKey from, List<BeuiDayKey> targets) {
    final source = _week[from] ?? _dayOff;
    final next = Map<BeuiDayKey, BeuiDayAvailability>.of(_week);
    final taken = {
      for (final day in _week.values)
        for (final range in day.ranges) range.id,
    };
    for (final t in targets) {
      next[t] = BeuiDayAvailability(
        enabled: source.enabled,
        ranges: [
          for (final r in source.ranges) r.copyWith(id: _copyId(t, taken)),
        ],
      );
    }
    _commit(next);
  }

  /// Rebuilds the clock labels and weekday names when the locale, the clock
  /// style or the step changes.
  void _syncFormat(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final alwaysUse24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final key = (locale, alwaysUse24, widget.step);
    if (_formatKey == key) return;
    _formatKey = key;

    final material = MaterialLocalizations.of(context);
    String timeLabel(String value) {
      final parts = value.split(':');
      return material.formatTimeOfDay(
        TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
        alwaysUse24HourFormat: alwaysUse24,
      );
    }

    _timeLabel = timeLabel;
    _options = buildOptions(widget.step, label: timeLabel);
    _dayNames = _weekdayNames(material);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final t = BeuiTranslator.of(
      context,
      'availabilityScheduler',
      beuiAvailabilitySchedulerMessages,
      widget.labels,
    );
    _syncFormat(context);
    final week = _week;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 576), // max-w-xl
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < BeuiDayKey.values.length; i++)
            // `divide-y`: a Container (not a DecoratedBox) so the 1px rule
            // occupies layout height the way a CSS border-top does.
            Container(
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : Border(top: BorderSide(color: colors.border)),
              ),
              child: DayRow(
                key: ValueKey(BeuiDayKey.values[i]),
                day: BeuiDayKey.values[i],
                names: _dayNames,
                t: t,
                state: week[BeuiDayKey.values[i]] ?? _dayOff,
                options: _options,
                timeLabel: _timeLabel,
                onChanged: (next) => _setDay(BeuiDayKey.values[i], next),
                onCopy: (targets) => _copyDay(BeuiDayKey.values[i], targets),
              ),
            ),
        ],
      ),
    );
  }
}

/// A day the owner's week does not mention.
const _dayOff = BeuiDayAvailability(enabled: false, ranges: []);

/// The seven weekday names, Monday first, in the material locale's language.
///
/// Read out of the full dates Material formats (it has no weekday names of its
/// own, and the package does not depend on `intl`): the leading word of
/// 5 January 2026, a Monday, onward. Where the date does not start with the
/// weekday, or two names come out the same, the English names are used.
List<String> _weekdayNames(MaterialLocalizations material) {
  final leading = RegExp(r'^[^\p{Nd}\s,،]+', unicode: true);
  final names = [
    for (var day = 5; day < 12; day++)
      leading
              .stringMatch(material.formatFullDate(DateTime(2026, 1, day)))
              ?.trim() ??
          '',
  ];
  return names.contains('') || names.toSet().length < 7
      ? [for (final d in BeuiDayKey.values) d.label]
      : names;
}
