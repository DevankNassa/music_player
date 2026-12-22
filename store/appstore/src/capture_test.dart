// Renders the real app screens for the App Store screenshots.
//
//   flutter test store/appstore/src/capture_test.dart
//
// Writes store/appstore/src/screens/<light|dark>-<screen>.png at 1320x2868
// (a 6.9" iPhone: 440x956 points at 3x). The songs are made up. The status
// bar area is left empty; graphics.html paints one on top.
//
// Lives outside test/ so `flutter test` in CI doesn't run it.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/main.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/state/library_store.dart';
import 'package:insta_playlist/state/queue_player.dart';
import 'package:insta_playlist/state/tag_pad_settings.dart';
import 'package:insta_playlist/state/theme_settings.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

const _size = Size(1320, 2868);
const _ratio = 3.0;
const _out = 'store/appstore/src/screens';

// A made-up library that looks like someone's real one: moods, occasions,
// languages and eras, all as free-form tags.
final _songs = <Song>[
  _s('Sunroof Down', 'The Long Drive', {'road trip', 'summer', 'sing-along'}),
  _s('Campfire Song', 'The Pinecones', {'road trip', 'family', 'sing-along'}),
  _s('Heart Rate', 'Iron Pulse', {'workout', 'upbeat'}),
  _s('Morning Fog', 'Paper Lanterns', {'chill', 'morning', 'instrumental'}),
  _s('Open Highway', 'The Long Drive', {'road trip', 'upbeat'}),
  _s('Neon Avenue', 'Night Shift', {'late night', 'explicit', 'party'}),
  _s('Baarish Ki Shaam', 'Mehfil Project', {'hindi', 'rainy day', 'chill'}),
  _s('Last Rep', 'Iron Pulse', {'workout', 'explicit'}),
  _s('Sunday Pancakes', 'The Pinecones', {'family', 'morning'}),
  _s('Rainy Window', 'Paper Lanterns', {'rainy day', 'focus', 'instrumental'}),
  _s('Coastline', 'Saltwater Radio', {'road trip', 'summer', 'chill'}),
  _s('Deep Work', 'Low Tide', {'focus', 'instrumental'}),
  _s('Dil Ki Gaadi', 'Mehfil Project', {'hindi', 'road trip', 'sing-along'}),
  _s('Static Hearts', 'Night Shift', {'late night', '90s'}),
  _s('Tape Deck', 'Saltwater Radio', {'90s', 'road trip', 'explicit'}),
  _s('First Light', 'Low Tide', {'morning', 'focus'}),
  _s('Bhangra Engine', 'Dhol Theory', {'punjabi', 'party', 'workout'}),
  _s('Slow Motion', 'Velvet Hours', {'late night', 'chill'}),
];

Song _s(String title, String artist, Set<String> tags) => Song(
  filePath: '/music/${title.toLowerCase().replaceAll(' ', '-')}.mp3',
  title: title,
  artist: artist,
  tags: tags,
);

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await _loadFonts();
  JustAudioPlatform.instance = _FakePlatform();
  WidgetsApp.debugAllowBannerOverride = false;
  // "Ask for a mix" as it looks with Apple Intelligence on. Needs the iOS
  // check in lib/services/apple_services.dart _call lifted while capturing.
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('insta_playlist/intelligence'),
    (call) async => call.method == 'askAvailability' ? 'available' : null,
  );
  Directory(_out).createSync(recursive: true);

  for (final brightness in Brightness.values) {
    final theme = brightness.name;

    testWidgets('$theme screens', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = _size;
      tester.view.devicePixelRatio = _ratio;
      tester.view.padding = const FakeViewPadding(top: 62 * _ratio, bottom: 34 * _ratio);
      tester.view.viewPadding = const FakeViewPadding(top: 62 * _ratio, bottom: 34 * _ratio);
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      final library = LibraryStore()..addSongs(_songs);
      final player = QueuePlayer();
      final tagPad = TagPadSettings();
      for (final tag in ['road trip', 'chill', 'workout', 'focus']) {
        tagPad.pin(tag);
      }

      await tester.runAsync(() async {
        // Start on "Sunroof Down", a minute and a bit in.
        await player.setQueue(_songs, startIndex: 0);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      await tester.pumpWidget(
        InstantPlaylistApp(
          libraryStore: library,
          queuePlayer: player,
          tagPadSettings: tagPad,
          themeSettings: ThemeSettings(),
        ),
      );
      // The launch cover takes a few seconds to clear.
      for (var i = 0; i < 8; i++) {
        await _settle(tester);
      }

      // Library.
      await _shoot(tester, '$theme-library');

      // Player.
      await tester.tap(find.text('Player').last);
      await _settle(tester);
      await _shoot(tester, '$theme-player');

      // Tag pad.
      await tester.tap(find.text('Tag').last);
      await _settle(tester);
      await _shoot(tester, '$theme-tag');

      // Mix: road trip ONLY, sing-along ANY, explicit NO.
      await tester.tap(find.text('Mix').last);
      await _settle(tester);
      for (final tag in ['road trip', 'sing-along', 'explicit']) {
        await tester.tap(find.text('+ $tag'));
        await _settle(tester);
      }
      // Tapping a tag in the sentence steps it any → only → never.
      await tester.tap(_inSentence('road trip'));
      await _settle(tester);
      await tester.tap(_inSentence('explicit'));
      await _settle(tester);
      await tester.tap(_inSentence('explicit'));
      await _settle(tester);
      await _shoot(tester, '$theme-mix');
      // ...and with the matching songs listed.
      await tester.tap(find.text('songs match'));
      await _settle(tester);
      await _shoot(tester, '$theme-mix-open');

      // Settings → music folders.
      await tester.tap(find.text('Library').last);
      await _settle(tester);
      await tester.tap(find.byIcon(Icons.settings_outlined).first);
      await _settle(tester);
      await _shoot(tester, '$theme-settings');

      // Pause so the player's position timer stops and the test ends cleanly.
      await tester.runAsync(player.pause);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      debugDefaultTargetPlatformOverride = null;
    });
  }
}

/// The sentence chip for [tag] (the fader label shows the same text).
Finder _inSentence(String tag) => find.text(tag).last;

/// The disc spins forever while playing, so pumpAndSettle would never
/// return; a fixed pump lets transitions finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _shoot(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    final image = await layer.toImage(Offset.zero & _size);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

/// flutter_test draws text in a box font unless the real fonts are loaded.
Future<void> _loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

// ---- A stand-in for the native audio player (as in test/queue_player_test.dart),
// parked at 1:12 of 3:38 and playing.

class _FakePlayer extends AudioPlayerPlatform {
  final _events = StreamController<PlaybackEventMessage>.broadcast();
  int _index = 0;
  int _length = 0;

  _FakePlayer(super.id);

  void _emit() => _events.add(
    PlaybackEventMessage(
      processingState: ProcessingStateMessage.ready,
      updateTime: DateTime.now(),
      updatePosition: const Duration(minutes: 1, seconds: 12),
      bufferedPosition: const Duration(minutes: 3, seconds: 38),
      duration: const Duration(minutes: 3, seconds: 38),
      icyMetadata: null,
      currentIndex: _index,
      androidAudioSessionId: null,
    ),
  );

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _events.stream;

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    final playlist = request.audioSourceMessage as ConcatenatingAudioSourceMessage;
    _length = playlist.children.length;
    _index = request.initialIndex ?? 0;
    _emit();
    return LoadResponse(duration: const Duration(minutes: 3, seconds: 38));
  }

  @override
  Future<ConcatenatingInsertAllResponse> concatenatingInsertAll(
    ConcatenatingInsertAllRequest request,
  ) async {
    if (request.index <= _index) _index += request.children.length;
    _length += request.children.length;
    _emit();
    return ConcatenatingInsertAllResponse();
  }

  @override
  Future<ConcatenatingRemoveRangeResponse> concatenatingRemoveRange(
    ConcatenatingRemoveRangeRequest request,
  ) async {
    final removed = request.endIndex - request.startIndex;
    if (request.endIndex <= _index) _index -= removed;
    _length -= removed;
    _emit();
    return ConcatenatingRemoveRangeResponse();
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async {
    if (request.index != null) _index = request.index!.clamp(0, _length - 1);
    _emit();
    return SeekResponse();
  }

  @override
  Future<PlayResponse> play(PlayRequest request) => Completer<PlayResponse>().future;
  @override
  Future<PauseResponse> pause(PauseRequest request) async => PauseResponse();
  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async => SetVolumeResponse();
  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async => SetSpeedResponse();
  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest request) async => SetPitchResponse();
  @override
  Future<SetSkipSilenceResponse> setSkipSilence(SetSkipSilenceRequest request) async =>
      SetSkipSilenceResponse();
  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async =>
      SetLoopModeResponse();
  @override
  Future<SetShuffleModeResponse> setShuffleMode(SetShuffleModeRequest request) async =>
      SetShuffleModeResponse();
  @override
  Future<SetShuffleOrderResponse> setShuffleOrder(SetShuffleOrderRequest request) async =>
      SetShuffleOrderResponse();
  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async => DisposeResponse();
}

class _FakePlatform extends JustAudioPlatform with MockPlatformInterfaceMixin {
  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async => _FakePlayer(request.id);

  @override
  Future<DisposePlayerResponse> disposePlayer(DisposePlayerRequest request) async =>
      DisposePlayerResponse();

  @override
  Future<DisposeAllPlayersResponse> disposeAllPlayers(DisposeAllPlayersRequest request) async =>
      DisposeAllPlayersResponse();
}
