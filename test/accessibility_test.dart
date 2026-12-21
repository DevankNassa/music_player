// Automated checks for ACCESSIBILITY.md (the items tagged "auto"). The
// device checks in that file cover what a test can't: how VoiceOver
// actually sounds, timing of announcements, and the system settings.

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/main.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/screens/filter_switches_screen.dart';
import 'package:insta_playlist/screens/library_screen.dart';
import 'package:insta_playlist/screens/player_screen.dart';
import 'package:insta_playlist/state/library_store.dart';
import 'package:insta_playlist/state/queue_player.dart';
import 'package:insta_playlist/state/tag_pad_settings.dart';
import 'package:insta_playlist/state/theme_settings.dart';
import 'package:insta_playlist/theme/organic.dart';
import 'package:insta_playlist/widgets/now_playing_bar.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:provider/provider.dart';

import 'fake_audio.dart';

final _songs = [
  Song(filePath: '/m/a.mp3', title: 'Holocene', artist: 'Bon Iver', tags: {'chill', 'rain'}),
  Song(filePath: '/m/b.mp3', title: 'Midnight City', artist: 'M83', tags: {'chill', 'drive'}),
  Song(filePath: '/m/c.mp3', title: 'Untagged song'),
];

const _phone = Size(390, 844);
const _wcagMinimum = MinimumTapTargetGuideline(
  size: Size(24, 24),
  link: 'https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html',
);

/// Everything VoiceOver was asked to announce.
final _announcements = <String>[];

Future<QueuePlayer> _pumpApp(
  WidgetTester tester, {
  Size size = _phone,
  double textScale = 1,
  FakeAccessibilityFeatures? features,
  ThemeSettings? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  if (features != null) tester.platformDispatcher.accessibilityFeaturesTestValue = features;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  _announcements.clear();
  tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
    SystemChannels.accessibility,
    (message) async {
      final map = message as Map<Object?, Object?>;
      if (map['type'] == 'announce') {
        _announcements.add((map['data']! as Map<Object?, Object?>)['message']! as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
      SystemChannels.accessibility,
      null,
    ),
  );
  // Made outside the fake clock: just_audio's streams run on real timers.
  final player = (await tester.runAsync(() async {
    final player = QueuePlayer();
    await player.setQueue(_songs);
    return player;
  }))!;
  await tester.pumpWidget(
    InstantPlaylistApp(
      queuePlayer: player,
      libraryStore: LibraryStore()..addSongs(_songs),
      themeSettings: theme,
    ),
  );
  // Past the launch cover. The disc spins while playing, so the app never
  // settles; pump a fixed time instead.
  await tester.pump(const Duration(seconds: 2));
  return player;
}

/// Lets just_audio's real-timer streams deliver, then draws the result.
Future<void> _settlePlayer(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _openTab(WidgetTester tester, String tab) async {
  await tester.tap(find.text(tab).last);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _patch(WidgetTester tester, String tag) async {
  tester.semantics.tap(find.semantics.byLabel(tag));
  await tester.pump(const Duration(milliseconds: 300));
}

/// The item VoiceOver names [label]. Icon buttons are named by their
/// tooltip, which VoiceOver reads as the name.
SemanticsFinder _node(String label) => find.semantics.byPredicate(
  (n) => n.label == label || (n.label.isEmpty && n.getSemanticsData().tooltip == label),
  describeMatch: (_) => 'item named "$label"',
);

/// The heading named [label] (a tab can share its name).
SemanticsFinder _heading(String label) => find.semantics.byPredicate(
  (n) => n.label == label && n.getSemanticsData().flagsCollection.isHeader,
);

SemanticsData _data(String label) => _node(label).evaluate().single.getSemanticsData();

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
}

void main() {
  setUp(() => JustAudioPlatform.instance = FakeAudioPlatform());

  group('faders (ACCESSIBILITY.md section 1)', () {
    testWidgets('F1–F7: each fader is one adjustable item', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpApp(tester);
      await _openTab(tester, 'Mix');

      // F6: six empty faders, not adjustable.
      for (var i = 1; i <= 6; i++) {
        expect(
          _node('Empty fader $i'),
          isSemantics(
            hint: 'Add a tag from the list below.',
            hasEnabledState: true,
            isEnabled: false,
            hasIncreaseAction: false,
            hasTapAction: false,
          ),
        );
      }

      // F7: the "+ chill" item puts chill on the first free fader.
      expect(_node('chill'), isSemantics(isButton: true, hint: 'Puts this tag on a free fader'));
      await _patch(tester, 'chill');
      expect(_announcements.last, 'chill is on fader 1, set to any.');
      await _patch(tester, 'rain');
      expect(_announcements.last, 'rain is on fader 2, set to any.');

      // F1: label is the tag, value is position and count.
      expect(
        _node('chill'),
        isSemantics(
          isSlider: true,
          value: 'Any. 2 songs match',
          increasedValue: 'Only. 1 song matches',
          decreasedValue: 'Never. 0 songs match',
          hint: 'Double-tap to step through only, any and never.',
          hasIncreaseAction: true,
          hasDecreaseAction: true,
          hasTapAction: true,
          hasLongPressAction: true,
          customActions: const [
            CustomSemanticsAction(label: 'Set to only'),
            CustomSemanticsAction(label: 'Set to any'),
            CustomSemanticsAction(label: 'Set to never'),
            CustomSemanticsAction(label: 'Remove from the mix'),
          ],
        ),
      );

      // F2: swipe up toward ONLY, stops at the top.
      tester.semantics.increase(_node('chill'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_data('chill').value, 'Only. 1 song matches');
      expect(_node('chill'), isSemantics(hasIncreaseAction: false));
      expect(find.text('ONLY'), findsOneWidget);

      tester.semantics.decrease(_node('chill'));
      await tester.pump(const Duration(milliseconds: 300));
      tester.semantics.decrease(_node('chill'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_data('chill').value, 'Never. 0 songs match');
      expect(_node('chill'), isSemantics(hasDecreaseAction: false));

      // F3: double-tap steps never → any → only.
      tester.semantics.tap(_node('chill'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_data('chill').value, 'Any. 2 songs match');
      tester.semantics.tap(_node('chill'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_data('chill').value, 'Only. 1 song matches');

      // F4: the Actions rotor.
      tester.semantics.customAction(
        _node('chill'),
        const CustomSemanticsAction(label: 'Set to never'),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(_data('chill').value, 'Never. 0 songs match');

      // F5: freeing it.
      tester.semantics.customAction(
        _node('chill'),
        const CustomSemanticsAction(label: 'Remove from the mix'),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(_announcements.last, 'chill removed from the mix.');
      expect(_node('Empty fader 1'), isSemantics(isEnabled: false));
      // Back in the list to patch.
      expect(_node('chill'), isSemantics(isButton: true));

      semantics.dispose();
    });

    testWidgets('M1–M3: the sentence reads as one line; results and Reset', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpApp(tester);
      await _openTab(tester, 'Mix');

      expect(_heading('Mix'), findsOne);
      expect(_node('Play every song.'), findsOne);
      expect(
        _node('Reset'),
        isSemantics(isButton: true, isEnabled: false, hint: 'Frees all six faders'),
      );

      await _patch(tester, 'chill');
      await _patch(tester, 'rain');
      await _patch(tester, 'drive');
      tester.semantics.increase(_node('chill'));
      await tester.pump(const Duration(milliseconds: 300));
      tester.semantics.decrease(_node('drive'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_node('Play songs tagged chill and any of rain but never drive.'), findsOne);

      expect(
        _node('1 song matches'),
        isSemantics(isButton: true, hasExpandedState: true, hint: 'Shows the songs'),
      );
      expect(find.text('song matches'), findsOneWidget);
      tester.semantics.tap(_node('1 song matches'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_node('1 song matches'), isSemantics(isExpanded: true, hint: 'Hides the songs'));
      expect(_node('Now playing: Holocene. Tags: chill, rain'), isSemantics(isButton: true));
      expect(_node('Reset'), isSemantics(isEnabled: true));

      semantics.dispose();
    });

    testWidgets('F10: arrows, Enter and Delete work a focused fader', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpApp(tester);
      await _openTab(tester, 'Mix');
      await _patch(tester, 'chill');

      final fader = find.byKey(const ValueKey('fader-0'));
      Focus.of(
        tester.element(find.descendant(of: fader, matching: find.byType(GestureDetector)).first),
      ).requestFocus();
      await tester.pump();

      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump(const Duration(milliseconds: 300));
      }

      await press(LogicalKeyboardKey.arrowUp);
      expect(_data('chill').value, 'Only. 2 songs match');
      await press(LogicalKeyboardKey.arrowDown);
      await press(LogicalKeyboardKey.arrowDown);
      expect(_data('chill').value, 'Never. 1 song matches');
      await press(LogicalKeyboardKey.enter);
      expect(_data('chill').value, 'Any. 2 songs match');
      await press(LogicalKeyboardKey.delete);
      expect(_node('Empty fader 1'), findsOne);

      semantics.dispose();
    });

    testWidgets('F11: at 200% text the faders wrap into two rows', (tester) async {
      await _pumpApp(tester, textScale: 2);
      await _openTab(tester, 'Mix');
      final first = tester.getTopLeft(find.byKey(const ValueKey('fader-0')));
      final third = tester.getTopLeft(find.byKey(const ValueKey('fader-2')));
      final fourth = tester.getTopLeft(find.byKey(const ValueKey('fader-3')));
      expect(third.dy, first.dy);
      expect(fourth.dy, greaterThan(first.dy + 100));
      expect(tester.takeException(), isNull);
    });

    testWidgets('F9: each fader is at least 44 pt wide and tall', (tester) async {
      await _pumpApp(tester);
      await _openTab(tester, 'Mix');
      for (var i = 0; i < 6; i++) {
        final size = tester.getSize(find.byKey(ValueKey('fader-$i')));
        expect(size.width, greaterThanOrEqualTo(44), reason: 'fader $i');
        expect(size.height, greaterThanOrEqualTo(120), reason: 'fader $i');
      }
    });
  });

  group('player, dock and tabs', () {
    testWidgets('P5: the seek bar skips 10 seconds', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpApp(tester);
      await _openTab(tester, 'Player');
      await _settlePlayer(tester);

      expect(
        _node('Playback position'),
        isSemantics(
          isSlider: true,
          value: '0:00 of 3:00',
          increasedValue: '0:10 of 3:00',
          hasIncreaseAction: true,
        ),
      );
      fakeSeeks.clear();
      tester.semantics.increase(_node('Playback position'));
      await _settlePlayer(tester);
      // From wherever the song had got to, so 10 s and a fraction.
      expect(fakeSeeks.last?.inSeconds, 10);

      semantics.dispose();
    });

    testWidgets('P2, P6, P7: header, transport, shuffle and repeat', (tester) async {
      final semantics = tester.ensureSemantics();
      final player = await _pumpApp(tester);
      await _openTab(tester, 'Player');
      await _settlePlayer(tester);

      expect(_node('Now playing, 1 of 3'), isSemantics(isHeader: true));
      expect(_node('Previous'), isSemantics(isButton: true, isEnabled: false));
      expect(_node('Next'), isSemantics(isButton: true, isEnabled: true));
      expect(_node('Pause'), isSemantics(isButton: true));
      expect(_node('Shuffle'), isSemantics(hasToggledState: true, isToggled: false));
      expect(_node('Repeat'), isSemantics(isButton: true, value: 'Off'));
      expect(_node('Tags'), isSemantics(isHeader: true));
      expect(_node('Remove chill'), isSemantics(isButton: true));
      expect(_node('Add tag'), isSemantics(isButton: true));

      tester.semantics.tap(_node('Repeat'));
      await _settlePlayer(tester);
      expect(player.loopMode, LoopMode.all);
      expect(_data('Repeat').value, 'All songs');

      tester.semantics.tap(_node('Shuffle'));
      await _settlePlayer(tester);
      expect(_node('Shuffle'), isSemantics(isToggled: true));

      semantics.dispose();
    });

    testWidgets('N2: the dock is one item with next / previous actions', (tester) async {
      final semantics = tester.ensureSemantics();
      final player = await _pumpApp(tester);
      await _settlePlayer(tester);

      const next = CustomSemanticsAction(label: 'Next song');
      expect(
        _node('Now playing: Holocene, Bon Iver'),
        isSemantics(isButton: true, hint: 'Opens the player', customActions: const [next]),
      );
      final previousButton = find.descendant(
        of: find.byType(NowPlayingBar),
        matching: find.byTooltip('Previous'),
      );
      expect(tester.getSize(previousButton).width, greaterThanOrEqualTo(44));

      tester.semantics.customAction(_node('Now playing: Holocene, Bon Iver'), next);
      await _settlePlayer(tester);
      expect(player.currentSong?.title, 'Midnight City');

      semantics.dispose();
    });

    testWidgets('N1, L1, L2: tabs, Library heading and song rows', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpApp(tester);
      await _settlePlayer(tester);

      expect(_heading('Library'), findsOne);
      final libraryTab = find.semantics.byPredicate(
        (n) => n.label == 'Library' && n.getSemanticsData().role == SemanticsRole.tab,
      );
      expect(libraryTab, isSemantics(isSelected: true, hasTapAction: true));
      expect(
        find.semantics.byPredicate(
          (n) => n.label == 'Mix' && n.getSemanticsData().role == SemanticsRole.tab,
        ),
        isSemantics(isSelected: false),
      );
      expect(
        _node('Now playing: Holocene, Bon Iver. Tags: chill, rain'),
        isSemantics(isButton: true, hint: 'Pauses'),
      );
      expect(
        _node('Midnight City, M83. Tags: chill, drive'),
        isSemantics(isButton: true, hint: 'Plays this song'),
      );
      expect(_node('Untagged song'), isSemantics(isButton: true));
      expect(_node('Add'), isSemantics(isButton: true, hint: 'Adds music'));
      expect(
        _node('Shuffle'),
        isSemantics(isButton: true, hint: 'Plays the whole library in random order'),
      );

      semantics.dispose();
    });

    testWidgets('T1, T2: Tag tab header and tiles as switches', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpApp(tester);
      await _openTab(tester, 'Tag');

      expect(_node('Tagging, 1 of 3'), isSemantics(isHeader: true));
      expect(_node('chill, 2 songs'), isSemantics(hasToggledState: true, isToggled: true));
      expect(_node('drive, 1 song'), isSemantics(hasToggledState: true, isToggled: false));
      expect(_node('New tag'), isSemantics(isButton: true));

      semantics.dispose();
    });

    testWidgets('K2: Space plays and pauses when nothing has focus', (tester) async {
      final player = await _pumpApp(tester);
      await _settlePlayer(tester);
      expect(player.isPlaying, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await _settlePlayer(tester);
      expect(player.isPlaying, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await _settlePlayer(tester);
      expect(player.isPlaying, isTrue);
    });
  });

  group('every tab', () {
    for (final (name, size) in [
      ('iPhone portrait', _phone),
      ('iPhone landscape', const Size(844, 390)),
      ('iPad landscape', const Size(1180, 820)),
    ]) {
      testWidgets('every tappable item has a label and is at least 24 pt on $name', (tester) async {
        final semantics = tester.ensureSemantics();
        await _pumpApp(tester, size: size);
        await _settlePlayer(tester);
        for (final tab in ['Library', 'Player', 'Tag', 'Mix']) {
          if (find.text(tab).evaluate().isEmpty) continue; // no Player tab on iPad
          await _openTab(tester, tab);
          if (tab == 'Mix') {
            await _patch(tester, 'chill');
            await _patch(tester, 'rain');
          }
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: tab);
          await expectLater(tester, meetsGuideline(_wcagMinimum), reason: tab);
        }
        semantics.dispose();
      });
    }

    testWidgets('Settings and Pinned tags: labels and 24 pt targets', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpApp(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(_wcagMinimum));
      expect(_heading('Settings'), findsOne);
      expect(_node('Back'), isSemantics(isButton: true));
      expect(_node('Appearance'), isSemantics(isHeader: true));
      expect(
        _node('Disc colour from album art'),
        isSemantics(hasToggledState: true, isToggled: true, hasTapAction: true),
      );
      expect(
        _node('Stronger contrast'),
        isSemantics(hasToggledState: true, isToggled: false, hasTapAction: true),
      );
      tester.semantics.tap(_node('Stronger contrast'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(Organic.of(tester.element(find.text('Appearance'))).strong, isTrue);

      await tester.scrollUntilVisible(find.text('Pinned tags'), 200);
      await tester.tap(find.text('Pinned tags'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(_wcagMinimum));
      expect(_node('Pin chill'), isSemantics(isButton: true));
      expect(_node('Delete chill from all songs'), isSemantics(isButton: true));
      expect(_node('A to Z'), isSemantics(isSelected: true));
      expect(_node('chill\n2 songs'), findsOne);
      tester.semantics.tap(_node('Pin chill'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(_node('1\nchill\n2 songs'), findsOne);
      expect(_node('Move chill up'), isSemantics(isButton: true, isEnabled: false));
      expect(_node('Unpin chill'), isSemantics(isButton: true));
      semantics.dispose();
    });
  });

  group('larger text (section 8)', () {
    for (final scale in [2.0, 3.1]) {
      testWidgets('X1/X2: Settings and Pinned tags at ${scale}x', (tester) async {
        await _pumpApp(tester, textScale: scale);
        await tester.tap(find.byTooltip('Settings'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull, reason: 'Settings');
        await tester.scrollUntilVisible(find.text('Pinned tags'), 200);
        await tester.tap(find.text('Pinned tags'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull, reason: 'Pinned tags');
      });

      testWidgets('X1/X2: the add-tag sheet at ${scale}x', (tester) async {
        await _pumpApp(tester, textScale: scale);
        await _openTab(tester, 'Player');
        final addTag = find.text('+ Add tag');
        await tester.ensureVisible(addTag);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(addTag);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('New tag…'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Add-a-tag sheet');
      });

      testWidgets('X2: the last rows scroll clear of the dock at ${scale}x', (tester) async {
        await _pumpApp(tester, textScale: scale);
        for (final (tab, screen) in [('Library', LibraryScreen), ('Mix', FilterSwitchesScreen)]) {
          await _openTab(tester, tab);
          final list = find.descendant(
            of: find.byType(screen),
            matching: find.byWidgetPredicate(
              (w) => w is ListView && w.scrollDirection == Axis.vertical,
            ),
          );
          final space = tester.widget<ListView>(list.first).padding!;
          final covered =
              tester.getRect(list.first).bottom - tester.getRect(find.byType(NowPlayingBar)).top;
          expect(
            space.resolve(TextDirection.ltr).bottom,
            greaterThanOrEqualTo(covered),
            reason: '$tab list ends under the dock',
          );
        }
      });

      testWidgets('X1/X2: every tab at ${scale}x', (tester) async {
        final semantics = tester.ensureSemantics();
        await _pumpApp(tester, textScale: scale);
        for (final tab in ['Player', 'Tag', 'Mix', 'Library']) {
          await _openTab(tester, tab);
          if (tab == 'Mix') {
            final mixList = find
                .descendant(
                  of: find.byType(FilterSwitchesScreen),
                  matching: find.byType(Scrollable),
                )
                .first;
            for (final tag in ['chill', 'rain']) {
              final chip = find.text('+ $tag');
              await tester.scrollUntilVisible(chip, 200, scrollable: mixList);
              // Scroll it as high as it goes: clear of the dock (X2).
              await tester.ensureVisible(chip);
              await tester.pump(const Duration(milliseconds: 300));
              await tester.tap(chip);
              await tester.pump(const Duration(milliseconds: 300));
            }
            await tester.scrollUntilVisible(
              find.byKey(const ValueKey('fader-0')),
              -200,
              scrollable: mixList,
            );
            await tester.pump(const Duration(milliseconds: 300));
            expect(find.text('ONLY').evaluate().length + find.text('ANY').evaluate().length, 2);
          }
          expect(tester.takeException(), isNull, reason: tab);
        }
        semantics.dispose();
      });
    }
  });

  group('1.1.0 additions (sections 2, 5, 8)', () {
    for (final scale in [1.0, 2.0, 3.1]) {
      testWidgets('Apple Music switch, pinned buttons and Save at ${scale}x', (tester) async {
        final semantics = tester.ensureSemantics();
        await _pumpApp(tester, textScale: scale);
        final context = tester.element(find.byType(FilterSwitchesScreen, skipOffstage: false));
        Provider.of<LibraryStore>(context, listen: false).setAppleMusicSongs([
          Song.appleMusic(id: '1', title: 'Royals', artist: 'Lorde', tags: {'pop'}),
        ]);
        Provider.of<TagPadSettings>(context, listen: false).pin('drive');
        await tester.pump(const Duration(milliseconds: 300));

        // Library: the On this phone / Apple Music switch.
        await _openTab(tester, 'Library');
        expect(find.byType(SegmentedButton<bool>), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Library');
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: 'Library');

        // Mix: the pinned tag is a big button that reads like the chips.
        await _openTab(tester, 'Mix');
        final mixList = find
            .descendant(of: find.byType(FilterSwitchesScreen), matching: find.byType(Scrollable))
            .first;
        await tester.scrollUntilVisible(find.text('+ drive'), 200, scrollable: mixList);
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          _node('drive'),
          isSemantics(isButton: true, hint: 'Puts this tag on a free fader', hasTapAction: true),
        );
        tester.semantics.tap(_node('drive'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(_announcements.last, 'drive is on fader 1, set to any.');
        expect(tester.takeException(), isNull, reason: 'Mix');

        // Save appears once a fader has a tag.
        await tester.scrollUntilVisible(find.text('Save'), -200, scrollable: mixList);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Save'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Mix results');
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: 'Mix');
        semantics.dispose();
      });
    }
  });

  group('contrast (section 9)', () {
    testWidgets('C1: Increase Contrast picks the stronger palette', (tester) async {
      await _pumpApp(tester, features: const FakeAccessibilityFeatures(highContrast: true));
      expect(Organic.of(tester.element(find.text('Library').first)).strong, isTrue);
    });

    testWidgets('C1: the in-app switch turns it on too', (tester) async {
      final theme = ThemeSettings()..setStrongContrast(true);
      await _pumpApp(tester, theme: theme);
      expect(Organic.of(tester.element(find.text('Library').first)).strong, isTrue);
    });

    test('text and controls meet WCAG AA in dark and both stronger palettes', () {
      for (final (name, c) in [
        ('dark', OrganicColors.dark),
        ('stronger light', OrganicColors.light.stronger()),
        ('stronger dark', OrganicColors.dark.stronger()),
      ]) {
        void text(String what, Color fg, Color bg) =>
            expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name: $what');
        void control(String what, Color fg, Color bg) =>
            expect(_contrast(fg, bg), greaterThanOrEqualTo(3), reason: '$name: $what');

        text('body text', c.text, c.bg);
        text('secondary text on bg', c.neutral700, c.bg);
        text('secondary text on surface', c.neutral700, c.surface);
        text('selected tab, eyebrows', c.accent700, c.bg);
        text('results count', c.accent700, c.surface);
        text('fader ONLY / applied tags', c.neutral100, c.accent2_600);
        text('fader ANY', c.neutral100, c.neutral500);
        text('fader NO', c.neutral100, c.accent);
        text('buttons', c.bg, c.accent);
        text('"+ tag" chips', c.accent700, c.bg);
        text('snackbar', c.neutral100, c.neutral900);
        control('ANY knob on its track', c.neutral500, c.neutral200);
        control('ONLY knob on its track', c.accent2_600, c.neutral200);
        control('NO knob on its track', c.accent, c.neutral200);
        control('play icon', c.bg, c.accent);
      }
    });

    test('default light: the small fixes made in this build', () {
      const c = OrganicColors.light;
      // Unselected tabs and field hints now use neutral700; "every song" and
      // the "+ tag" chips moved a shade darker too. See D1 for the rest.
      expect(_contrast(c.neutral700, c.bg), greaterThanOrEqualTo(4.5));
      expect(_contrast(c.neutral700, c.surface), greaterThanOrEqualTo(4.5));
      expect(_contrast(c.accent700, c.bg), greaterThanOrEqualTo(4.5));
    });
  });

  group('motion (C4)', () {
    testWidgets('with Reduce Motion the Player opens without sliding', (tester) async {
      await _pumpApp(tester, features: const FakeAccessibilityFeatures(disableAnimations: true));
      await tester.tap(
        find.descendant(of: find.byType(NowPlayingBar), matching: find.text('Holocene')),
      );
      await tester.pump();
      expect(tester.getTopLeft(find.byType(PlayerScreen).last).dy, 0);
    });

    testWidgets('without it the Player slides up', (tester) async {
      await _pumpApp(tester);
      await tester.tap(
        find.descendant(of: find.byType(NowPlayingBar), matching: find.text('Holocene')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.getTopLeft(find.byType(PlayerScreen).last).dy, greaterThan(100));
    });

    testWidgets('F14: fader knobs jump under Reduce Motion', (tester) async {
      await _pumpApp(tester, features: const FakeAccessibilityFeatures(disableAnimations: true));
      await _openTab(tester, 'Mix');
      final knobs = tester.widgetList<AnimatedPositioned>(find.byType(AnimatedPositioned));
      expect(knobs, isNotEmpty);
      expect(knobs.every((k) => k.duration == Duration.zero), isTrue);
    });
  });
}
