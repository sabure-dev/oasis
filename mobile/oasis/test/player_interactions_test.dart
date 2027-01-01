import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oasis/screens/player_screen.dart';
import 'package:oasis/services/app_updater_types.dart';
import 'package:oasis/services/lyrics_service.dart';
import 'package:oasis/theme/oasis_tokens.dart';

Widget _wrap(
  Widget child, {
  bool disableAnimations = false,
  Size size = const Size(390, 844),
}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: size, disableAnimations: disableAnimations),
      child: Scaffold(
        backgroundColor: const Color(0xFF132238),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: child,
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('ScrubFocusTimeline (SoundCloud 1365151233)', () {
    testWidgets('touch drag shows preview pill and commits only on release',
        (tester) async {
      final commits = <Duration>[];
      final scrubStates = <bool>[];

      await tester.pumpWidget(
        _wrap(
          ScrubFocusTimeline(
            position: const Duration(seconds: 30),
            duration: const Duration(seconds: 120),
            onSeekCommit: commits.add,
            onScrubbingChanged: scrubStates.add,
          ),
        ),
      );

      final track = find.byKey(const Key('scrub_timeline_track'));
      final rect = tester.getRect(track);

      final gesture = await tester.startGesture(
        Offset(rect.left + rect.width * 0.25, rect.center.dy),
      );
      await gesture.moveTo(
        Offset(rect.left + rect.width * 0.75, rect.center.dy),
      );
      await tester.pumpAndSettle();

      // Preview pill visible, dimming triggered, nothing committed yet
      expect(find.byKey(const Key('scrub_floating_timestamp')), findsOneWidget);
      expect(scrubStates, [true]);
      expect(commits, isEmpty);

      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('scrub_floating_timestamp')), findsNothing);
      expect(scrubStates, [true, false]);
      expect(commits.length, 1);
      expect(commits.single.inSeconds, closeTo(90, 2));
    });

    testWidgets('Escape cancels active scrub without committing preview',
        (tester) async {
      final commits = <Duration>[];
      final scrubStates = <bool>[];

      await tester.pumpWidget(
        _wrap(
          ScrubFocusTimeline(
            position: const Duration(seconds: 20),
            duration: const Duration(seconds: 100),
            onSeekCommit: commits.add,
            onScrubbingChanged: scrubStates.add,
          ),
        ),
      );

      final track = find.byKey(const Key('scrub_timeline_track'));
      final rect = tester.getRect(track);

      final gesture = await tester.startGesture(
        Offset(rect.left + rect.width * 0.2, rect.center.dy),
      );
      await gesture.moveTo(
        Offset(rect.left + rect.width * 0.8, rect.center.dy),
      );
      await tester.pump();
      expect(find.byKey(const Key('scrub_floating_timestamp')), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('scrub_floating_timestamp')), findsNothing);
      expect(scrubStates, [true, false]);
      expect(commits, isEmpty);

      await gesture.up();
    });

    testWidgets('keyboard arrows, Shift+arrow, Home, and End seek accurately',
        (tester) async {
      final commits = <Duration>[];

      await tester.pumpWidget(
        _wrap(
          ScrubFocusTimeline(
            position: const Duration(seconds: 30),
            duration: const Duration(seconds: 120),
            onSeekCommit: commits.add,
          ),
        ),
      );

      // Focus the timeline
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(commits.last, const Duration(seconds: 35));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(commits.last, const Duration(seconds: 25));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(commits.last, const Duration(seconds: 45));

      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      expect(commits.last, Duration.zero);

      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      expect(commits.last, const Duration(seconds: 120));
    });

    testWidgets('reduced motion keeps floating pill without overshoot scale',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          ScrubFocusTimeline(
            position: const Duration(seconds: 10),
            duration: const Duration(seconds: 100),
            onSeekCommit: (_) {},
          ),
          disableAnimations: true,
        ),
      );

      final track = find.byKey(const Key('scrub_timeline_track'));
      final rect = tester.getRect(track);
      final gesture = await tester.startGesture(rect.center);
      await gesture.moveTo(Offset(rect.left + rect.width * 0.6, rect.center.dy));
      await tester.pump();

      expect(find.byKey(const Key('scrub_floating_timestamp')), findsOneWidget);
      final animatedScale = tester.widget<AnimatedScale>(
        find.ancestor(
          of: find.byKey(const Key('scrub_floating_timestamp')),
          matching: find.byType(AnimatedScale),
        ),
      );
      expect(animatedScale.duration, Duration.zero);
      expect(animatedScale.scale, 1.0);
      await gesture.up();
    });
  });

  group('MorphVolumeControl (Apple Music Sing 1087415773)', () {
    testWidgets('tap expands upward from bottom anchor and auto-collapses',
        (tester) async {
      double volume = 0.5;
      bool expanded = false;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return _wrap(
              SizedBox(
                height: 240,
                child: MorphVolumeControl(
                  volume: volume,
                  expanded: expanded,
                  autoCollapseDelay: const Duration(milliseconds: 500),
                  onVolumeChanged: (v) => setState(() => volume = v),
                  onExpandedChanged: (e) => setState(() => expanded = e),
                ),
              ),
            );
          },
        ),
      );

      final surface = find.byKey(const Key('morph_volume_surface'));
      final collapsedRect = tester.getRect(surface);
      expect(collapsedRect.height, closeTo(44, 0.5));

      await tester.tap(surface);
      await tester.pumpAndSettle();

      final expandedRect = tester.getRect(surface);
      expect(expandedRect.height, greaterThan(150));
      // Bottom anchor remains pinned in place
      expect(expandedRect.bottom, closeTo(collapsedRect.bottom, 1.0));

      // Auto-collapse fires after inactivity
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(tester.getRect(surface).height, closeTo(44, 0.5));
    });

    testWidgets('vertical drag updates volume and keeps anchor intact',
        (tester) async {
      double volume = 0.2;
      bool expanded = true;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return _wrap(
              SizedBox(
                height: 240,
                child: MorphVolumeControl(
                  volume: volume,
                  expanded: expanded,
                  onVolumeChanged: (v) => setState(() => volume = v),
                  onExpandedChanged: (e) => setState(() => expanded = e),
                ),
              ),
            );
          },
        ),
      );

      final surface = find.byKey(const Key('morph_volume_surface'));
      final rect = tester.getRect(surface);

      final gesture = await tester.startGesture(
        Offset(rect.center.dx, rect.bottom - 20),
      );
      await gesture.moveTo(Offset(rect.center.dx, rect.top + 10));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(volume, greaterThan(0.8));
    });

    testWidgets('keyboard Enter, arrows, M mute, and Escape work end-to-end',
        (tester) async {
      double volume = 0.5;
      bool expanded = false;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return _wrap(
              SizedBox(
                height: 240,
                child: MorphVolumeControl(
                  volume: volume,
                  expanded: expanded,
                  onVolumeChanged: (v) => setState(() => volume = v),
                  onExpandedChanged: (e) => setState(() => expanded = e),
                ),
              ),
            );
          },
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(expanded, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(volume, closeTo(0.55, 0.001));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(volume, closeTo(0.50, 0.001));

      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pump();
      expect(volume, 0.0);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pump();
      expect(volume, closeTo(0.50, 0.001));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(expanded, isFalse);
    });

    testWidgets('reduced motion snaps immediately without overshoot',
        (tester) async {
      bool expanded = false;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return _wrap(
              SizedBox(
                height: 240,
                child: MorphVolumeControl(
                  volume: 0.5,
                  expanded: expanded,
                  onVolumeChanged: (_) {},
                  onExpandedChanged: (e) => setState(() => expanded = e),
                ),
              ),
              disableAnimations: true,
            );
          },
        ),
      );

      final surface = find.byKey(const Key('morph_volume_surface'));
      await tester.tap(surface);
      await tester.pump();

      // Immediate full settle without overshoot (exact target height 172)
      expect(tester.getRect(surface).height, closeTo(172, 0.5));
    });

    testWidgets('renders cleanly at narrow (360px) and wide (1024px) sizes',
        (tester) async {
      for (final size in [const Size(360, 780), const Size(1024, 768)]) {
        await tester.pumpWidget(
          _wrap(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScrubFocusTimeline(
                  position: const Duration(seconds: 42),
                  duration: const Duration(seconds: 215),
                  onSeekCommit: (_) {},
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 200,
                  child: MorphVolumeControl(
                    volume: 0.7,
                    expanded: true,
                    onVolumeChanged: (_) {},
                    onExpandedChanged: (_) {},
                  ),
                ),
              ],
            ),
            size: size,
          ),
        );
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('AnimatedMorphPlayPauseButton (Apple Music 1397339491)', () {
    testWidgets('toggles between play and pause icons on tap', (tester) async {
      bool playing = false;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrap(
            AnimatedMorphPlayPauseButton(
              isPlaying: playing,
              onPressed: () => setState(() => playing = !playing),
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      await tester.tap(find.byKey(const Key('morph_play_pause_button')));
      await tester.pumpAndSettle();
      expect(playing, isTrue);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    });

    testWidgets('respects reduced motion with zero scale animation',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          AnimatedMorphPlayPauseButton(
            isPlaying: false,
            onPressed: () {},
          ),
          disableAnimations: true,
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('morph_play_pause_button'))),
      );
      await tester.pump();
      final animatedScale = tester.widget<AnimatedScale>(
        find.descendant(
          of: find.byKey(const Key('morph_play_pause_button')),
          matching: find.byType(AnimatedScale),
        ),
      );
      expect(animatedScale.duration, Duration.zero);
      expect(animatedScale.scale, 1.0);
      await gesture.up();
    });
  });

  group('SpeedRulerSlider (Spotify 1868520227)', () {
    testWidgets('horizontal drag updates playback speed in 0.05x steps',
        (tester) async {
      double rate = 1.0;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrap(
            SpeedRulerSlider(
              rate: rate,
              onChanged: (r) => setState(() => rate = r),
            ),
          ),
        ),
      );

      final track = find.byKey(const Key('speed_ruler_track'));
      final center = tester.getCenter(track);
      // Dragging left increases speed (~16px per 0.05x step)
      await tester.dragFrom(center, const Offset(-80, 0));
      await tester.pumpAndSettle();
      expect(rate, greaterThan(1.15));
      expect(rate, lessThanOrEqualTo(2.0));
    });

    testWidgets('keyboard arrows, Shift+arrow, Home, and End work',
        (tester) async {
      double rate = 1.0;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrap(
            SpeedRulerSlider(
              rate: rate,
              onChanged: (r) => setState(() => rate = r),
            ),
          ),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(rate, closeTo(1.05, 0.001));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(rate, closeTo(1.30, 0.001));

      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(rate, closeTo(0.5, 0.001));

      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pump();
      expect(rate, closeTo(2.0, 0.001));
    });
  });

  group('Pointer focus polish', () {
    testWidgets('dragging ScrubFocusTimeline does not leave a focus border',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          ScrubFocusTimeline(
            position: const Duration(seconds: 20),
            duration: const Duration(seconds: 120),
            onSeekCommit: (_) {},
          ),
        ),
      );

      final track = find.byKey(const Key('scrub_timeline_track'));
      final rect = tester.getRect(track);
      await tester.dragFrom(
        Offset(rect.left + rect.width * 0.2, rect.center.dy),
        Offset(rect.width * 0.4, 0),
      );
      await tester.pumpAndSettle();

      final container = tester.widget<AnimatedContainer>(
        find.descendant(
          of: track,
          matching: find.byType(AnimatedContainer),
        ).first,
      );
      expect(container.decoration, isNull);
    });
  });

  group('CoverFlowCarousel & SlidingSegmentBar', () {
    testWidgets('CoverFlowCarousel opens centered on 3rd item (index 2)',
        (tester) async {
      final focused = <int>[];
      await tester.pumpWidget(
        _wrap(
          CoverFlowCarousel(
            itemCount: 5,
            viewportFraction: 0.4,
            itemBuilder: (_, index, isFocused) {
              if (isFocused) focused.add(index);
              return Container(
                key: ValueKey('cf_$index'),
                width: 120,
                height: 120,
                color: Colors.amber,
                child: Text('$index'),
              );
            },
          ),
          size: const Size(800, 600),
        ),
      );
      await tester.pumpAndSettle();
      expect(focused.contains(2), isTrue);
      // Flanking neighbors are visible on both sides
      expect(find.byKey(const ValueKey('cf_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('cf_3')), findsOneWidget);
    });

    testWidgets('SlidingSegmentBar switches active tab on tap', (tester) async {
      int selected = 0;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (_, setState) => _wrap(
            SlidingSegmentBar(
              labels: const ['Playlists', 'Artists', 'Albums', 'Uploads'],
              selectedIndex: selected,
              onChanged: (i) => setState(() => selected = i),
            ),
            size: const Size(600, 400),
          ),
        ),
      );
      await tester.tap(find.text('Uploads'));
      await tester.pumpAndSettle();
      expect(selected, 3);
    });

    testWidgets('SlidingSegmentBar fits 4 tabs on 320px narrow mobile width',
        (tester) async {
      int selected = 0;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (_, setState) => _wrap(
            SlidingSegmentBar(
              labels: const ['Playlists', 'Artists', 'Albums', 'Uploads'],
              selectedIndex: selected,
              onChanged: (i) => setState(() => selected = i),
            ),
            size: const Size(320, 640),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final label in const ['Playlists', 'Artists', 'Albums', 'Uploads']) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(find.text('Uploads'));
      await tester.pumpAndSettle();
      expect(selected, 3);
    });

    testWidgets('AnimatedRemovableItem animates out and fires onRemove',
        (tester) async {
      bool removed = false;
      await tester.pumpWidget(
        _wrap(
          AnimatedRemovableItem(
            onRemove: () => removed = true,
            builder: (_, triggerRemove) => TextButton(
              onPressed: triggerRemove,
              child: const Text('Remove me'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Remove me'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(removed, isFalse);
      await tester.pumpAndSettle();
      expect(removed, isTrue);
    });
  });

  group('LyricsService', () {
    test('cleanTitle strips track numbers, extensions, and noisy tags', () {
      expect(
        LyricsService.cleanTitle('01 - Stressed Out (Official Video).mp3'),
        'Stressed Out',
      );
      expect(
        LyricsService.cleanTitle('04. My_Song [Remastered 2020].flac'),
        'My Song',
      );
    });

    test('parseLrc parses synced timestamps in order', () {
      final lines = LyricsService.parseLrc(
        '[00:12.50]Second line\n[00:05.00]First line\n[01:02.300]Third line',
      );
      expect(lines.length, 3);
      expect(lines[0].text, 'First line');
      expect(lines[0].timestamp, const Duration(seconds: 5));
      expect(lines[1].timestamp, const Duration(seconds: 12, milliseconds: 500));
      expect(
        lines[2].timestamp,
        const Duration(minutes: 1, seconds: 2, milliseconds: 300),
      );
    });
  });

  group('AppUpdater version comparison', () {
    test('compares semver and build numbers accurately', () {
      expect(isRemoteVersionNewer('v1.0.1', '1.0.0+1'), isTrue);
      expect(isRemoteVersionNewer('v1.0.0+2', '1.0.0+1'), isTrue);
      expect(isRemoteVersionNewer('v1.0.0+1', '1.0.0+1'), isFalse);
      expect(isRemoteVersionNewer('v0.9.9', '1.0.0'), isFalse);
    });
  });
}
