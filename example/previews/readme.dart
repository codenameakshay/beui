// Writes the README's gallery from the catalog, so the two cannot disagree.
import 'package:beui_example/explorer/catalog.dart';

import 'scenes.dart';

const _start = '<!-- gallery:start -->';
const _end = '<!-- gallery:end -->';
const _live = 'https://codenameakshay.github.io/beui/?slug=';
const _columns = 3;

/// The gallery block for [version], markers included.
String readmeGallery(String version) {
  final text = StringBuffer()
    ..writeln(_start)
    ..writeln(
      '<!-- Written by `dart tool/previews.dart readme`. Do not edit. -->',
    );
  for (final section in ExploreSection.values) {
    final all = entriesFor(section);
    final shown = [
      for (final entry in all)
        if (!isSoundPad(entry.slug)) entry,
    ];
    final open = section == ExploreSection.components ? ' open' : '';
    text
      ..writeln()
      ..writeln('<details$open>')
      ..writeln(
        '<summary><b>${section.title}</b> (${all.length}): '
        '${section.subtitle}</summary>',
      )
      ..writeln('<br/>')
      ..writeln('<table>');
    for (var i = 0; i < shown.length; i += _columns) {
      text.writeln('<tr>');
      for (final entry in shown.skip(i).take(_columns)) {
        text.writeln(
          '<td width="33%"><a href="$_live${entry.slug}">'
          '<img src="${previewUrl(version, entry.slug)}" '
          'alt="${entry.title}" width="270" loading="lazy" /><br/>'
          '<sub><b>${entry.title}</b></sub></a></td>',
        );
      }
      text.writeln('</tr>');
    }
    text.writeln('</table>');
    final sounds = [
      for (final entry in all)
        if (isSoundPad(entry.slug))
          '<a href="$_live${entry.slug}">${entry.title}</a>',
    ];
    if (sounds.isNotEmpty) {
      text.writeln('<p>Hear one: ${sounds.join(', ')}.</p>');
    }
    text.writeln('</details>');
  }
  text.write(_end);
  return '$text';
}

/// Where the GIF of [slug] lives for [version].
String previewUrl(String version, String slug) =>
    'https://raw.githubusercontent.com/codenameakshay/beui/previews/'
    'v$version/$slug.gif';

/// [readme] with its gallery block replaced.
String withGallery(String readme, String version) {
  final from = readme.indexOf(_start);
  final to = readme.indexOf(_end);
  if (from < 0 || to < from) {
    throw const FormatException('README.md has lost its gallery markers.');
  }
  return readme.replaceRange(from, to + _end.length, readmeGallery(version));
}
