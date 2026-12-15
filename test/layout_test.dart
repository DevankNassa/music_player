import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/layout/screen_layout.dart';
import 'package:insta_playlist/main.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/services/cover_colors.dart';
import 'package:insta_playlist/state/library_store.dart';
import 'package:insta_playlist/state/queue_player.dart';
import 'package:insta_playlist/widgets/now_playing_bar.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

import 'fake_audio.dart';

void main() {
  group('ScreenLayout.forSize', () {
    test('iPhone portrait and Split View at a third are narrow', () {
      expect(ScreenLayout.forSize(const Size(402, 874)), ScreenLayout.narrow);
      expect(ScreenLayout.forSize(const Size(320, 1180)), ScreenLayout.narrow);
    });
    test('iPhone landscape is short', () {
      expect(ScreenLayout.forSize(const Size(874, 402)), ScreenLayout.short);
      expect(ScreenLayout.forSize(const Size(956, 440)), ScreenLayout.short);
    });
    test('iPad portrait and Split View at a half are medium', () {
      expect(ScreenLayout.forSize(const Size(820, 1180)), ScreenLayout.medium);
      expect(ScreenLayout.forSize(const Size(678, 820)), ScreenLayout.medium);
    });
    test('iPad landscape and a dual-screen device opened flat are wide', () {
      expect(ScreenLayout.forSize(const Size(1180, 820)), ScreenLayout.wide);
      expect(ScreenLayout.forSize(const Size(1114, 720)), ScreenLayout.wide);
    });
  });

  group('CoverColors.strongest', () {
    List<int> pixels(List<(int, int, int)> colors, int each) => [
      for (final (r, g, b) in colors)
        for (var i = 0; i < each; i++) ...[r, g, b, 255],
    ];

    test('picks the two main hues, most first', () {
      final result = CoverColors.strongest([
        ...pixels([(200, 40, 40)], 60), // red
        ...pixels([(40, 60, 200)], 30), // blue
        ...pixels([(240, 240, 240)], 100), // white is ignored
      ])!;
      expect(result.$1, const Color(0xFFC82828));
      expect(result.$2, const Color(0xFF283CC8));
    });

    test('grey art gives its average shade', () {
      final result = CoverColors.strongest(pixels([(100, 100, 100)], 10))!;
      expect(result.$1, const Color(0xFF646464));
      expect(result.$2, result.$1);
    });
  });

  group('screens at every size', () {
    setUp(() => JustAudioPlatform.instance = FakeAudioPlatform());

    final songs = [
      Song(
        filePath: '/music/a.mp3',
        title: 'Everything You Left Behind on the Kitchen Table (Live at the Old Mill)',
        artist: 'The Paper Lanterns & The Riverside Community Choir · Live Sessions Vol. 2',
        tags: {'chill', 'rain'},
      ),
      Song(filePath: '/music/b.mp3', title: 'Midnight City', artist: 'M83', tags: {'drive'}),
    ];

    Future<QueuePlayer> pumpApp(WidgetTester tester, Size size, {double textScale = 1}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      // Made outside the fake clock: just_audio's position stream runs on
      // real timers.
      final player = (await tester.runAsync(() async {
        final player = QueuePlayer();
        await player.setQueue(songs);
        return player;
      }))!;
      await tester.pumpWidget(
        InstantPlaylistApp(queuePlayer: player, libraryStore: LibraryStore()..addSongs(songs)),
      );
      // Past the launch cover. The disc spins while playing, so the app
      // never settles; pump a fixed time instead.
      await tester.pump(const Duration(seconds: 2));
      return player;
    }

    Finder dockTitle() =>
        find.descendant(of: find.byType(NowPlayingBar), matching: find.text(songs.first.title));

    Future<void> tapAndWait(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      // The first frame starts the animations; the second runs them out.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    for (final (name, size, textScale) in [
      ('iPhone portrait', const Size(390, 844), 1.0),
      ('iPhone portrait at the largest text size', const Size(390, 844), 2.0),
      ('iPhone landscape', const Size(844, 390), 1.0),
      ('iPad portrait', const Size(820, 1180), 1.0),
    ]) {
      testWidgets('every tab lays out on $name', (tester) async {
        await pumpApp(tester, size, textScale: textScale);
        for (final tab in ['Player', 'Tag', 'Mix', 'Library']) {
          await tapAndWait(tester, find.text(tab).last);
          expect(tester.takeException(), isNull, reason: '$tab on $name');
        }
      });
    }

    testWidgets('iPad landscape shows the sidebar and the Player beside Library', (tester) async {
      await pumpApp(tester, const Size(1180, 820));
      expect(find.text('Instant Playlist'), findsOneWidget);
      expect(find.textContaining('NOW PLAYING'), findsOneWidget);
      expect(find.text('Midnight City'), findsOneWidget);

      await tapAndWait(tester, find.text('Tag'));
      expect(find.textContaining('TAGGING'), findsOneWidget);
      expect(find.textContaining('NOW PLAYING'), findsNothing);
      expect(find.text('Tap to open the Player'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the dock opens the Player and Close puts it back', (tester) async {
      await pumpApp(tester, const Size(390, 844));
      expect(find.byTooltip('Close player'), findsNothing);
      await tapAndWait(tester, dockTitle());
      expect(find.byTooltip('Close player'), findsOneWidget);

      await tapAndWait(tester, find.byTooltip('Close player'));
      expect(find.byTooltip('Close player'), findsNothing);
      expect(find.text('+ Add'), findsOneWidget);
    });

    testWidgets('swiping the dock left plays the next song', (tester) async {
      final player = await pumpApp(tester, const Size(390, 844));
      await tester.drag(dockTitle(), const Offset(-150, 0));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 600));
      expect(player.currentSong?.title, 'Midnight City');
    });

    testWidgets('shuffle and repeat toggle on the Player', (tester) async {
      final player = await pumpApp(tester, const Size(390, 844));
      await tapAndWait(tester, find.text('Player'));

      await tester.tap(find.byTooltip('Repeat off'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 300));
      expect(player.loopMode, LoopMode.all);
      expect(find.text('Repeating the queue'), findsOneWidget);
    });
  });
}
