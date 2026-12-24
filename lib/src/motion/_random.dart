import 'dart:async';
import 'dart:math' as math;

/// The generator behind every widget that picks something at random.
///
/// Unseeded in an app. A zone that sets `#beuiRandomSeed` to an int gets the
/// same sequence each time, which is how the preview recorder (example/previews)
/// makes two recordings of an unchanged widget identical.
math.Random beuiRandom() {
  final seed = Zone.current[#beuiRandomSeed];
  return math.Random(seed is int ? seed : null);
}
