import 'package:clock/clock.dart';

/// The stopwatch behind every widget that measures how long something took.
///
/// In an app it is Dart's own, which only goes forward. `clock.stopwatch()`
/// reads the time of day, so it jumps when the device corrects its clock. It is
/// used only where something replaced `clock`: a test, or the preview recorder.
Stopwatch beuiStopwatch() =>
    identical(clock, const Clock()) ? Stopwatch() : clock.stopwatch();
