import 'dart:async';
import 'dart:math';

/// A [Random] that the preview recorder can seed. See `example/previews`.
Random demoRandom() {
  final seed = Zone.current[#beuiRandomSeed];
  return Random(seed is int ? seed : null);
}
