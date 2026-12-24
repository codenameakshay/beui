// `flutter test` has no system fonts, so a recording loads every typeface the
// gallery shows: its own, the icons, and stand-ins for the platform's.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final family = entry['family'] as String;
    // Code asks for `monospace` with no other fallback, so its stand-in has the
    // symbols built in.
    if (family == 'monospace') continue;
    final loader = FontLoader(family);
    for (final font in (entry['fonts'] as List).cast<Map>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
  await _file('monospace', [
    'GeistMono-symbols',
    '../../assets/fonts/GeistMono-Medium',
  ]);
  await _file('Georgia', ['Gelasio']);
  await _file('serif', ['Gelasio']);
  await _file('Preview Symbols', ['NotoSansSymbols2-subset']);
  await _file('Preview Blocks', ['DejaVuSansMono-blocks']);
  return testMain();
}

Future<void> _file(String family, List<String> names) {
  final loader = FontLoader(family);
  for (final name in names) {
    final bytes = File('previews/fonts/$name.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  return loader.load();
}
