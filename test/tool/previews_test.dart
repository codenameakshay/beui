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
    expect(
      Difference.fromJson(json('x', 'www.bad.example')).title,
      isNot(contains('.')),
      reason: 'GitHub links a bare www. address',
    );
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

  test('a recording without frames is an error, not "no change"', () {
    expect(
      () => compare(
        recording('a', {'x': []}),
        recording('b', {'x': []}),
        Directory('${root.path}/out'),
      ),
      throwsStateError,
    );
  });

  test('a marker left behind takes no text with it, and does not pile up', () {
    const start = '<!-- previews:start -->', end = '<!-- previews:end -->';
    for (final stray in [start, end]) {
      var body = 'Mine.\n$stray\nAlso mine.';
      for (final section in ['first', 'second', 'third']) {
        body = withSection(body, section);
      }
      expect(body, contains('Also mine.'), reason: stray);
      expect(body, contains('third'));
      expect(body, isNot(contains('first')));
      expect(body, isNot(contains('second')));
    }
  });

  test('a long description still fits in what GitHub accepts', () {
    final report = {
      'compared': 200,
      'baseline': true,
      'differences': [
        for (var i = 0; i < 200; i++)
          Difference('w$i', 'W', 'Blocks', 'changed', 1).toJson(),
      ],
    };
    final mine = 'x' * 60000;
    final body = bodyWithPreviews(mine, report, 'https://x', page: 'https://p');
    expect(body.length, lessThanOrEqualTo(65536));
    expect(body, startsWith(mine));
    expect(body, contains('https://p'));
  });

  // The real commands, against a local repository and a stand-in for `gh`.
  group('publishing', () {
    const sha = '0123456789abcdef0123456789abcdef01234567';
    late Directory work;

    String git(List<String> args, [String? dir]) {
      final result = Process.runSync('git', args, workingDirectory: dir);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      return '${result.stdout}';
    }

    ProcessResult run(List<String> args, [Map<String, String>? env]) =>
        Process.runSync(
          '${Platform.environment['FLUTTER_ROOT']}/bin/dart',
          [File('tool/previews.dart').absolute.path, ...args],
          workingDirectory: work.path,
          environment: {
            'PATH': '${root.path}/bin:${Platform.environment['PATH']}',
            'GITHUB_REF_TYPE': 'branch',
            ...?env,
          },
        );

    String published(String path) =>
        git(['show', 'previews:$path'], '${root.path}/remote.git');

    setUp(() {
      git(['init', '-q', '--bare', '${root.path}/remote.git']);
      work = Directory('${root.path}/work')..createSync();
      git(['init', '-q'], work.path);
      git(['remote', 'add', 'origin', '${root.path}/remote.git'], work.path);
      // A branch whose name only ends the same.
      final other = ['-c', 'user.name=t', '-c', 'user.email=t@t', 'commit'];
      git([...other, '-q', '--allow-empty', '-m', 'x'], work.path);
      git(['push', '-q', 'origin', 'HEAD:refs/heads/old/previews'], work.path);
      File('${work.path}/pubspec.yaml').writeAsStringSync('version: 1.2.3\n');
      // Answers with 1.json, then 2.json; keeps what it is sent in sent.json.
      Directory('${root.path}/bin').createSync();
      File('${root.path}/bin/gh').writeAsStringSync('''
#!/bin/sh
cd '${root.path}'
if [ "\$2" = -X ]; then
  while [ "\$1" != --input ]; do shift; done
  cp "\$2" sent.json
else
  echo x >> calls
  cat "\$(wc -l < calls | tr -d ' ').json"
fi
''');
      Process.runSync('chmod', ['+x', '${root.path}/bin/gh']);
    });

    void pull(int call, String body, {String head = sha}) =>
        File('${root.path}/$call.json').writeAsStringSync(
          jsonEncode({
            'head': {'sha': head},
            'body': body,
          }),
        );

    Directory changed() {
      final out = Directory('${root.path}/report');
      compare(
        recording('a', {
          'x': ['1'],
        }),
        recording('b', {
          'x': ['2'],
        }),
        out,
      );
      return out;
    }

    test('creates the branch, and keeps an edit made while it pushed', () {
      pull(1, 'Before.');
      pull(2, 'Edited meanwhile.');
      final result = run(['publish-pr', changed().path, '7', sha]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(published('pr/7/0123456/x-after.gif'), contains('GIF89a b'));
      final sent = jsonDecode(
        File('${root.path}/sent.json').readAsStringSync(),
      );
      final body = (sent as Map)['body'] as String;
      expect(body, startsWith('Edited meanwhile.'));
      expect(body, contains('Recorded at 0123456.'));
      expect(body, contains('/previews/pr/7/0123456/x-before.gif'));
    });

    test('leaves a pull request with a newer commit alone', () {
      pull(1, '', head: 'f' * 40);
      final result = run(['publish-pr', changed().path, '7', sha]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(File('${root.path}/sent.json').existsSync(), isFalse);
    });

    test('refuses a report that repeats a widget, or is a link', () {
      for (var call = 1; call <= 3; call++) {
        pull(call, '');
      }
      final out = changed();
      final file = File('${out.path}/report.json');
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final one = (json['differences'] as List).single;
      final copy = File('${root.path}/copy.json')
        ..writeAsStringSync(jsonEncode(json));
      file.writeAsStringSync(
        jsonEncode({
          ...json,
          'differences': [one, one],
        }),
      );
      expect(run(['publish-pr', out.path, '7', sha]).exitCode, isNot(0));
      file.deleteSync();
      Link(file.path).createSync(copy.path);
      expect(run(['publish-pr', out.path, '7', sha]).exitCode, isNot(0));
      expect(File('${root.path}/sent.json').existsSync(), isFalse);
    });

    test('a tag publishes only the version it names', () {
      final gifs = recording('a', {
        'x': ['1'],
      });
      Map<String, String> tag(String name) => {
        'GITHUB_REF_TYPE': 'tag',
        'GITHUB_REF_NAME': name,
      };
      final wrong = run(['publish-version', gifs.path], tag('v1.2.4'));
      expect(wrong.exitCode, isNot(0));
      final right = run(['publish-version', gifs.path], tag('v1.2.3'));
      expect(right.exitCode, 0, reason: '${right.stderr}');
      expect(published('v1.2.3/x.gif'), contains('GIF89a a'));
    });
  }, skip: Platform.isWindows ? 'needs a shell script' : false);
}
