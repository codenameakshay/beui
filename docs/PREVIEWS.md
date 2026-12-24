# Widget previews

Every widget in the gallery has a recorded GIF. The README shows them, and they
are how a pull request proves what it changed: its description gets a before and
after of each widget that no longer looks or moves the same.

## How it works

`example/previews/record_test.dart` plays each gallery demo inside
`flutter test` and captures 25 frames a second. Nothing in a recording depends
on the moment it was made:

- time is the test's fake clock, starting at a fixed date;
- random choices are seeded (`beuiRandom` in `lib/src/motion/_random.dart`);
- photos and fonts come from `example/previews/`, never the network.

So an unchanged widget gives the same pixels every time. Each recording also
saves a fingerprint of every frame, and comparing two recordings is comparing
those. One changed pixel in one frame counts as a change.

Text and shaders are drawn a little differently on each operating system, so
only compare recordings made on the same machine. CI records both sides of a
pull request on the same runner.

Recordings use Flutter's software renderer. They do not prove how a widget looks
on a phone's GPU, how it sounds, or that it is smooth on a real device.

## On a pull request

1. `previews.yml` records the base and the pull request, and compares them.
2. `previews-publish.yml` puts the result in the description, between
   `previews:start` and `previews:end` markers. Text outside them is yours.

It runs again on every push. "No visual change" is a result too. If a widget you
did not mean to touch is listed, that is the bug this exists to catch.

GitHub only runs `previews-publish.yml` from the default branch, so a change to
that file, or to `tool/previews.dart`, takes effect there after it is merged.

## Adding or changing a widget

Add a scene for its slug to `example/previews/scenes.dart`: a few seconds that
show what the widget is for. A gallery entry without a scene fails
`example/test/previews_test.dart`. Then look at the result:

```bash
dart tool/previews.dart record --only my-widget   # build/previews/my-widget.gif
dart tool/previews.dart readme                     # adds it to the README
```

You need `ffmpeg`. Set `FLUTTER` to use a Flutter that is not on your `PATH`.

A widget that uses the time or chance must go through `package:clock`,
`beuiStopwatch` and `beuiRandom`, or it will show up as changed in every pull
request.

To compare two versions yourself, record each one and run
`dart tool/previews.dart compare BEFORE AFTER OUT`.

## Releasing

1. Change the version in `pubspec.yaml` and run `dart tool/previews.dart readme`.
   The README now points at that version's GIFs.
2. Before merging, run the **Previews** workflow by hand on the release branch.
   It records the gallery and publishes `vX.Y.Z/`. A new workflow file cannot be
   run by hand until it is on the default branch; the tag covers that case.
3. Merge, then push the `vX.Y.Z` tag. That records and publishes again from the
   exact code being released.

The GIFs live on the `previews` branch, one folder per version, so `main` stays
small and the README of an old version keeps showing the old widgets.
