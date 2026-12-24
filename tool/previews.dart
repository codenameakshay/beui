// Records the gallery's GIFs, compares two recordings, and publishes them.
//
//   dart tool/previews.dart record  [--out DIR] [--only a,b] [--shard I/N]
//   dart tool/previews.dart compare BEFORE AFTER OUT
//   dart tool/previews.dart readme
//   dart tool/previews.dart publish-version DIR
//   dart tool/previews.dart publish-pr REPORT PR SHA
//
// GIFs live on the `previews` branch, so they never weigh on `main`:
// `vX.Y.Z/<slug>.gif` for the README of each release, and
// `pr/<number>/<commit>/` for the before and after of a pull request.
// docs/PREVIEWS.md explains the whole system.
//
// Only `dart:` libraries, so CI can run it without `pub get`.
import 'dart:convert';
import 'dart:io';

const _repo = 'codenameakshay/beui';
const _branch = 'previews';
const _start = '<!-- previews:start -->';
const _end = '<!-- previews:end -->';

/// A pull request body holds 65,536 characters. Past this many widgets, or
/// fewer when the text is long, the rest go on the page the description links to.
const _maxInBody = 60;
const _maxBody = 65536;

/// What one pull request may publish. A fork decides what is in its report, and
/// everything published stays in the history of the previews branch.
const _maxDifferences = 500;
const _maxBytes = 300 << 20;

final _slug = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

Never _fail(String message) {
  stderr.writeln(message);
  exit(1);
}

Future<void> main(List<String> args) async {
  if (args.isEmpty) _fail('Say what to do. See the top of tool/previews.dart.');
  final rest = args.sublist(1);
  switch (args.first) {
    case 'record':
      await _record(rest);
    case 'compare' when rest.length == 3:
      compare(Directory(rest[0]), Directory(rest[1]), Directory(rest[2]));
    case 'readme':
      await _flutter(['test', '--update-goldens', 'test/previews_test.dart']);
    case 'publish-version' when rest.length == 1:
      await _publishVersion(Directory(rest[0]));
    case 'publish-pr' when rest.length == 3:
      await _publishPullRequest(Directory(rest[0]), rest[1], rest[2]);
    default:
      _fail('Unknown command: ${args.join(' ')}');
  }
}

// Recording -----------------------------------------------------------------

Future<void> _record(List<String> args) async {
  String? option(String name) {
    final i = args.indexOf(name);
    return i < 0 ? null : args[i + 1];
  }

  final out = Directory(option('--out') ?? 'build/previews')
    ..createSync(recursive: true);
  final only = option('--only')?.split(',');
  final shard = option('--shard')?.split('/');
  await _flutter(
    [
      'test',
      'previews/record_test.dart',
      if (only != null) ...['--name', '^(${only.join('|')})\$'],
      if (shard != null) ...[
        '--total-shards=${shard[1]}',
        '--shard-index=${shard[0]}',
      ],
    ],
    {'BEUI_PREVIEWS_OUT': out.absolute.path},
  );
  stdout.writeln('Recorded into ${out.path}');
}

Future<void> _flutter(List<String> args, [Map<String, String>? env]) async {
  final process = await Process.start(
    Platform.environment['FLUTTER'] ?? 'flutter',
    args,
    workingDirectory: 'example',
    environment: env,
    mode: ProcessStartMode.inheritStdio,
    runInShell: Platform.isWindows,
  );
  final code = await process.exitCode;
  if (code != 0) exit(code);
}

// Comparing -----------------------------------------------------------------

/// One widget that is not the same in two recordings.
class Difference {
  Difference(this.slug, this.title, this.section, this.kind, this.share);

  factory Difference.fromJson(Map<String, dynamic> json) {
    final slug = json['slug'] as String;
    final kind = json['kind'] as String;
    if (!_slug.hasMatch(slug) ||
        !const {'changed', 'new', 'removed'}.contains(kind)) {
      throw const FormatException('Not a preview, in report.json');
    }
    return Difference(
      slug,
      _plain(json['title'] as String),
      _plain(json['section'] as String),
      kind,
      (json['share'] as num).toDouble().clamp(0, 1),
    );
  }

  final String slug;
  final String title;
  final String section;

  /// `changed`, `new` or `removed`.
  final String kind;

  /// How much of the recording differs, from 0 to 1.
  final double share;

  Map<String, Object> toJson() => {
    'slug': slug,
    'title': title,
    'section': section,
    'kind': kind,
    'share': share,
  };
}

/// Titles go into Markdown, and a report can come from a fork. No dots: GitHub
/// makes a link of `www.example.com`.
String _plain(String text) {
  final clean = text.replaceAll(RegExp(r'[^\w &,+/-]'), '');
  return clean.length > 60 ? clean.substring(0, 60) : clean;
}

Map<String, Map<String, dynamic>> _recordings(Directory dir) => {
  if (dir.existsSync())
    for (final file in dir.listSync().whereType<File>())
      if (file.path.endsWith('.json'))
        if (jsonDecode(file.readAsStringSync())
            case {'slug': final String slug} && final Map<String, dynamic> json)
          slug: json,
};

/// Writes `report.json` and the GIFs of every difference into [out].
List<Difference> compare(Directory before, Directory after, Directory out) {
  final old = _recordings(before);
  final now = _recordings(after);
  if (now.isEmpty) _fail('No recordings in ${after.path}');
  final differences = <Difference>[];
  for (final slug in {...now.keys, ...old.keys}.toList()..sort()) {
    final a = old[slug];
    final b = now[slug];
    final shown = b ?? a!;
    var share = 1.0;
    if (a != null && b != null) {
      final x = (a['frames'] as List).cast<String>();
      final y = (b['frames'] as List).cast<String>();
      if (x.isEmpty || y.isEmpty) {
        throw StateError('$slug was recorded without a single frame.');
      }
      final length = x.length > y.length ? x.length : y.length;
      var different = 0;
      for (var i = 0; i < length; i++) {
        if (i >= x.length || i >= y.length || x[i] != y[i]) different++;
      }
      if (different == 0) continue;
      share = different / length;
    }
    differences.add(
      Difference(
        slug,
        shown['title'] as String,
        shown['section'] as String,
        a == null
            ? 'new'
            : b == null
            ? 'removed'
            : 'changed',
        share,
      ),
    );
    out.createSync(recursive: true);
    for (final (dir, name, has) in [
      (before, 'before', a != null),
      (after, 'after', b != null),
    ]) {
      final gif = File('${dir.path}/$slug.gif');
      if (has && gif.existsSync()) {
        gif.copySync('${out.path}/$slug-$name.gif');
      }
    }
  }
  out.createSync(recursive: true);
  File('${out.path}/report.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
      'compared': now.length,
      'baseline': old.isNotEmpty,
      'differences': differences,
    }),
  );
  stdout.writeln(
    old.isEmpty
        ? 'No earlier recordings to compare ${now.length} widgets with.'
        : '${differences.length} of ${now.length} widgets differ'
              '${differences.isEmpty ? '.' : ': '}'
              '${differences.map((d) => d.slug).join(', ')}',
  );
  return differences;
}

/// The Markdown for a report whose GIFs are served from [base]. It names
/// [commit], since it stays in the description if a later recording fails.
String describe(
  Map<String, dynamic> report,
  String base, {
  int limit = 1 << 30,
  String? page,
  String? commit,
}) {
  final compared = report['compared'] as int;
  final differences = [
    for (final json in report['differences'] as List)
      Difference.fromJson(json as Map<String, dynamic>),
  ];
  final text = StringBuffer('## Widget previews\n\n');
  if (commit != null) text.writeln('Recorded at $commit.\n');
  if (report['baseline'] != true) {
    text.writeln(
      'The base branch has no recordings yet, so there is nothing to compare '
      '$compared widgets with.',
    );
    return '$text';
  }
  if (differences.isEmpty) {
    text.writeln(
      'No visual change: all $compared widgets are identical, frame by frame, '
      'before and after.',
    );
    return '$text';
  }
  final counts = [
    for (final kind in const ['changed', 'new', 'removed'])
      if (differences.where((d) => d.kind == kind).length case final n
          when n > 0)
        '$n $kind',
  ];
  text.writeln('**${counts.join(', ')}** of $compared widgets.\n');
  final shown = differences.take(limit).toList();
  for (final d in shown) {
    String cell(String name) =>
        '<img src="$base/${d.slug}-$name.gif" width="360" '
        'alt="${d.title}, $name">';
    final note = switch (d.kind) {
      'new' => 'new',
      'removed' => 'removed',
      _ => '${(d.share * 100).ceil()}% of frames differ',
    };
    text
      ..writeln('### ${d.title} (${d.section}): $note\n')
      ..writeln('| Before | After |')
      ..writeln('| --- | --- |')
      ..writeln(
        '| ${d.kind == 'new' ? 'Not in the gallery' : cell('before')} '
        '| ${d.kind == 'removed' ? 'Not in the gallery' : cell('after')} |\n',
      );
  }
  if (shown.length < differences.length && page != null) {
    text.writeln(
      '**${differences.length - shown.length} more** are on '
      '[the full before and after page]($page).',
    );
  }
  return '$text';
}

/// Puts [section] between the markers in [body], or at its end.
String withSection(String body, String section) {
  final block = '$_start\n$section\n$_end';
  // The last pair, so a marker somebody left behind takes no text with it.
  final to = body.lastIndexOf(_end);
  final from = to < 0 ? -1 : body.lastIndexOf(_start, to);
  return from >= 0
      ? body.replaceRange(from, to + _end.length, block)
      : '${body.trimRight()}\n\n$block\n';
}

/// [body] with the previews of [report], as many as fit in a description.
String bodyWithPreviews(
  String body,
  Map<String, dynamic> report,
  String base, {
  String? page,
  String? commit,
}) {
  for (var limit = _maxInBody; ; limit -= 5) {
    final next = withSection(
      body,
      describe(report, base, limit: limit, page: page, commit: commit),
    );
    if (limit == 0 || next.length <= _maxBody) return next;
  }
}

// Publishing ----------------------------------------------------------------

Future<String> _run(String command, List<String> args, {String? dir}) async {
  final result = await Process.run(command, args, workingDirectory: dir);
  if (result.exitCode != 0) {
    _fail('$command ${args.join(' ')}\n${result.stdout}${result.stderr}');
  }
  return '${result.stdout}'.trim();
}

/// Checks out the previews branch, lets [write] change it, and pushes. Another
/// run may push first, so it starts over when that happens.
Future<void> _publish(
  String message,
  void Function(Directory checkout) write,
) async {
  final remote = await _run('git', ['remote', 'get-url', 'origin']);
  final header = await Process.run('git', [
    ...['config', '--get', 'http.https://github.com/.extraheader'],
  ]);
  for (var attempt = 1; ; attempt++) {
    final dir = Directory.systemTemp.createTempSync('beui-previews');
    Future<String> git(List<String> args) => _run('git', args, dir: dir.path);
    await git(['init', '-q', '-b', _branch]);
    await git(['remote', 'add', 'origin', remote]);
    final token = '${header.stdout}'.trim();
    if (token.isNotEmpty) {
      await git(['config', 'http.https://github.com/.extraheader', token]);
    }
    for (final key in const ['user.name', 'user.email']) {
      final value = await Process.run('git', ['config', '--get', key]);
      final own = '${value.stdout}'.trim();
      await git([
        ...['config', key],
        own.isNotEmpty
            ? own
            : key == 'user.name'
            ? 'github-actions[bot]'
            : '41898282+github-actions[bot]@users.noreply.github.com',
      ]);
    }
    final exists = await git(['ls-remote', 'origin', 'refs/heads/$_branch']);
    if (exists.isNotEmpty) {
      await git(['fetch', '-q', '--depth=1', 'origin', _branch]);
      await git(['reset', '-q', '--hard', 'FETCH_HEAD']);
    }
    write(dir);
    await git(['add', '-A']);
    if ((await git(['status', '--porcelain'])).isEmpty) {
      stdout.writeln('Already up to date.');
      return;
    }
    await git(['commit', '-q', '-m', message]);
    final push = await Process.run('git', [
      ...['push', '-q', 'origin', 'HEAD:refs/heads/$_branch'],
    ], workingDirectory: dir.path);
    dir.deleteSync(recursive: true);
    if (push.exitCode == 0) return;
    if (attempt == 5) _fail('Could not push:\n${push.stderr}');
    sleep(Duration(seconds: 2 * attempt));
  }
}

/// The version in pubspec.yaml.
String packageVersion() => RegExp(
  r'^version: (\S+)',
  multiLine: true,
).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!;

Future<void> _publishVersion(Directory from) async {
  final gifs = [
    for (final file in from.listSync().whereType<File>())
      if (file.path.endsWith('.gif')) file,
  ];
  if (gifs.isEmpty) _fail('No GIFs in ${from.path}');
  final version = 'v${packageVersion()}';
  final env = Platform.environment;
  if (env['GITHUB_REF_TYPE'] == 'tag' && env['GITHUB_REF_NAME'] != version) {
    _fail('The tag is ${env['GITHUB_REF_NAME']}, but pubspec.yaml: $version');
  }
  await _publish('$version previews', (checkout) {
    final to = Directory('${checkout.path}/$version');
    if (to.existsSync()) to.deleteSync(recursive: true);
    to.createSync(recursive: true);
    for (final gif in gifs) {
      gif.copySync('${to.path}/${gif.uri.pathSegments.last}');
    }
    _writeBranchReadme(checkout);
  });
  stdout.writeln('Published ${gifs.length} GIFs as $version');
}

void _writeBranchReadme(
  Directory checkout,
) => File('${checkout.path}/README.md').writeAsStringSync(
  'Recorded previews of every beUI widget. Written by '
  '[tool/previews.dart](https://github.com/$_repo/blob/main/tool/previews.dart); '
  'do not edit by hand.\n',
);

Future<void> _publishPullRequest(
  Directory from,
  String number,
  String sha,
) async {
  // The report may come from a fork, so nothing in it is trusted: names are
  // checked, titles are stripped, and only GIFs are copied.
  if (!RegExp(r'^\d{1,7}$').hasMatch(number) ||
      !RegExp(r'^[0-9a-f]{40}$').hasMatch(sha)) {
    _fail('The report does not name a pull request.');
  }
  // The description, or null when the pull request has a newer commit.
  Future<String?> current() async {
    final pull =
        jsonDecode(await _run('gh', ['api', 'repos/$_repo/pulls/$number']))
            as Map<String, dynamic>;
    if ((pull['head'] as Map)['sha'] == sha) {
      return pull['body'] as String? ?? '';
    }
    stdout.writeln('#$number has moved on from $sha. Nothing to publish.');
    return null;
  }

  if (await current() == null) return;
  final json = File('${from.path}/report.json');
  if (!_isFile(json) || json.lengthSync() > 1 << 20) _fail('Not a report.');
  final report = jsonDecode(json.readAsStringSync()) as Map<String, dynamic>;
  final slugs = {
    for (final json in report['differences'] as List)
      Difference.fromJson(json as Map<String, dynamic>).slug,
  };
  if (slugs.length != (report['differences'] as List).length ||
      slugs.length > _maxDifferences) {
    _fail('The report lists a widget twice, or more than $_maxDifferences.');
  }
  final commit = sha.substring(0, 7);
  final folder = 'pr/$number/$commit';
  final base = 'https://raw.githubusercontent.com/$_repo/$_branch/$folder';
  final page = 'https://github.com/$_repo/blob/$_branch/$folder/README.md';
  final gifs = [
    for (final slug in slugs)
      for (final name in const ['before', 'after'])
        if (File('${from.path}/$slug-$name.gif') case final file
            when _isGif(file))
          file,
  ];
  if (gifs.fold(0, (sum, gif) => sum + gif.lengthSync()) > _maxBytes) {
    _fail('More than ${_maxBytes >> 20} MB of GIFs.');
  }
  if (gifs.isNotEmpty) {
    await _publish('#$number at $commit', (checkout) {
      final all = Directory('${checkout.path}/pr/$number');
      if (all.existsSync()) all.deleteSync(recursive: true);
      Directory('${checkout.path}/$folder').createSync(recursive: true);
      for (final gif in gifs) {
        gif.copySync('${checkout.path}/$folder/${gif.uri.pathSegments.last}');
      }
      File(
        '${checkout.path}/$folder/README.md',
      ).writeAsStringSync(describe(report, base, commit: commit));
      _writeBranchReadme(checkout);
    });
  }
  // Read again: pushing takes a while, and somebody may have edited it.
  final latest = await current();
  if (latest == null) return;
  final body = bodyWithPreviews(
    latest,
    report,
    base,
    page: page,
    commit: commit,
  );
  final request = File('${Directory.systemTemp.path}/beui-pr-$number.json')
    ..writeAsStringSync(jsonEncode({'body': body}));
  await _run('gh', [
    ...['api', '-X', 'PATCH', 'repos/$_repo/pulls/$number'],
    ...['--input', request.path, '--silent'],
  ]);
  stdout.writeln('Updated the description of #$number');
}

/// A file itself, not a link to one.
bool _isFile(File file) =>
    FileSystemEntity.typeSync(file.path, followLinks: false) ==
    FileSystemEntityType.file;

bool _isGif(File file) {
  if (!_isFile(file)) return false;
  final size = file.lengthSync();
  if (size < 6 || size > 20 << 20) return false;
  final reader = file.openSync();
  try {
    return ascii
        .decode(reader.readSync(6), allowInvalid: true)
        .startsWith('GIF8');
  } finally {
    reader.closeSync();
  }
}
