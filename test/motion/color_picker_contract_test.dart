import 'dart:io';

import 'package:beui/src/motion/color_picker.dart';
import 'package:flutter_test/flutter_test.dart';

/// The keys of the source's `colorPickerMessages`, in its order.
const _sourceKeys = <String>[
  'dialog',
  'area',
  'areaRole',
  'areaValue',
  'hue',
  'hueValue',
  'opacity',
  'opacityValue',
  'hex',
  'saturation',
  'lightness',
  'red',
  'green',
  'blue',
  'opacityPercent',
  'eyeDropper',
];

void main() {
  test('the key set is the source colorPickerMessages', () {
    expect(beuiColorPickerMessages.keys.toList(), _sourceKeys);
  });

  test('the English defaults are the source copy', () {
    expect(
      beuiColorPickerMessages['areaValue'],
      'Saturation {saturation}%, brightness {brightness}%',
    );
    expect(beuiColorPickerMessages['hueValue'], '{value} degrees');
    expect(beuiColorPickerMessages['opacityValue'], '{value}%');
  });

  test('every key is read by the component source', () {
    final source = File('lib/src/motion/color_picker.dart').readAsStringSync();
    final unused = [
      for (final key in _sourceKeys)
        if (!source.contains("'$key'")) key,
    ];
    expect(unused, isEmpty);
  });
}
