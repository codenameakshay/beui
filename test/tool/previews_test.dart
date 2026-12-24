import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/previews.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('previews'));
  tearDown(() => root.deleteSync(recursive: true));

  Directory recording(String name, Map<String, List<String>> widgets) {
    final dir = Directory('${root.path}/$name')..createSync();
    widgets.forEach((slug, frames) {
      File('${dir.path}/$slug.gif').writeAsStringSync('GIF89a $name');
      File('${dir.path}/$slug.json').writeAsStringSync(
        jsonEncode({
          'slug': slug,
          'title': slug.toUpperCase(),
          'section': 'Components',
          'frames': frames,
        }),
      );
    });
    return dir;
  }

  Map<String, dynamic> report(Directory out) =>
      jsonDecode(File('${out.path}/report.json').readAsStringSync())
          as Map<String, dynamic>;

  test('reports only what differs, with both GIFs', () {
    final out = Directory('${root.path}/out');
    final found = compare(
      recording('a', {
        'same': ['1', '2'],
        'moved': ['1', '2', '3', '4'],
        'gone': ['1'],
      }),
      recording('b', {
        'same': ['1', '2'],
        'moved': ['1', '9', '3', '4'],
        'fresh': ['1'],
      }),
      out,
    );
    expect(
      {for (final d in found) d.slug: (d.kind, d.share)},
      {
        'fresh': ('new', 1.0),
        'gone': ('removed', 1.0),
        'moved': ('changed', 0.25),
      },
    );
    expect(File('${out.path}/moved-before.gif').existsSync(), isTrue);
    expect(File('${out.path}/moved-after.gif').existsSync(), isTrue);
    expect(File('${out.path}/fresh-before.gif').existsSync(), isFalse);
    expect(File('${out.path}/same-after.gif').existsSync(), isFalse);

    final text = describe(report(out), 'https://x');
    expect(text, contains('**1 changed, 1 new, 1 removed** of 3 widgets'));
    expect(text, contains('https://x/moved-before.gif'));
    expect(text, contains('25% of frames differ'));
    expect(text, isNot(contains('same')));
  });

  test('a recording that got longer has changed', () {
    final found = compare(
      recording('a', {
        'x': ['1'],
      }),
      recording('b', {
        'x': ['1', '1'],
      }),
      Directory('${root.path}/out'),
    );
    expect(found.single.kind, 'changed');
  });

  test('says so when nothing changed, or there is no baseline', () {
    final a = recording('a', {
      'x': ['1'],
    });
    final out = Directory('${root.path}/out');
    compare(a, a, out);
    expect(describe(report(out), ''), contains('No visual change'));
    compare(Directory('${root.path}/none'), a, out);
    expect(describe(report(out), ''), contains('no recordings yet'));
  });

  test('a long list spills onto the page it links to', () {
    final out = Directory('${root.path}/out');
    compare(
      recording('a', {
        'x': ['1'],
      }),
      recording('b', {
        for (var i = 0; i < 5; i++) 'w$i': ['1'],
      }),
      out,
    );
    final text = describe(report(out), 'b', limit: 2, page: 'https://page');
    expect('| Before | After |'.allMatches(text), hasLength(2));
    expect(text, contains('**4 more** are on'));
    expect(text, contains('https://page'));
  });

  test('refuses names and strips titles that a fork could abuse', () {
    Map<String, dynamic> json(String slug, String title) => {
      'slug': slug,
      'title': title,
      'section': 'Blocks',
      'kind': 'changed',
      'share': 1,
    };
    for (final slug in ['../../x', 'a/b', '', '-a', 'A']) {
      expect(
        () => Difference.fromJson(json(slug, 'x')),
        throwsFormatException,
        reason: slug,
      );
    }
    final title = Difference.fromJson(
      json('x', '](http://bad) <img src=x> @someone\n# hi'),
    ).title;
    expect(title, isNot(matches(r'[\[\]()<>@#\n:]')));
  });

  test('the description keeps its own text and one preview section', () {
    final once = withSection('My words.', 'first');
    final twice = withSection('$once\nMore.', 'second');
    expect(twice, startsWith('My words.'));
    expect(twice, contains('More.'));
    expect(twice, contains('second'));
    expect(twice, isNot(contains('first')));
    expect('previews:start'.allMatches(twice), hasLength(1));
  });
}
