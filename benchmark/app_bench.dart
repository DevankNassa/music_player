// Drives the real app over a folder of songs and prints timings.
//   BENCH_DIR=<folder> BENCH=<scan|read|tap|ui|tag|race|advance|probe|startup|delete> [BENCH_N=<count>] <app binary built in profile mode>
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/material.dart';
import 'package:insta_playlist/main.dart';
import 'package:insta_playlist/models/filter_switch.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/screens/setup_screen.dart';
import 'package:insta_playlist/services/apple_services.dart';
import 'package:insta_playlist/services/cover_colors.dart';
import 'package:insta_playlist/services/library_service.dart';
import 'package:insta_playlist/state/filtering.dart';
import 'package:insta_playlist/state/library_store.dart';
import 'package:insta_playlist/state/mix_state.dart';
import 'package:insta_playlist/state/queue_player.dart';
import 'package:insta_playlist/state/saved_mixes.dart';
import 'package:insta_playlist/state/tag_pad_settings.dart';
import 'package:insta_playlist/state/theme_settings.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:path_provider/path_provider.dart';

final frames = <FrameTiming>[];
// ignore: avoid_print
void out(String s) => Platform.isAndroid ? print('BENCH $s') : stdout.writeln('BENCH $s');
String ms(num us) => (us / 1000).toStringAsFixed(1);

/// Runs [body] and reports the UI-thread build time of the frames it caused.
Future<void> measure(String name, Future<void> Function() body) async {
  await Future<void>.delayed(const Duration(milliseconds: 1200));
  frames.clear();
  final sw = Stopwatch()..start();
  await body();
  final took = sw.elapsedMicroseconds;
  await Future<void>.delayed(const Duration(milliseconds: 1200));
  final b = [for (final f in frames) f.buildDuration.inMicroseconds]..sort();
  final sum = b.fold(0, (a, x) => a + x);
  out('$name: took ${ms(took)} ms; frames ${b.length}, build total ${ms(sum)} ms, '
      'median ${b.isEmpty ? 0 : ms(b[b.length ~/ 2])}, worst ${b.isEmpty ? 0 : ms(b.last)} ms, '
      'over 16ms ${b.where((x) => x > 16000).length}; rss ${ProcessInfo.currentRss >> 20} MB');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  JustAudioMediaKit.ensureInitialized();
  SchedulerBinding.instance.addTimingsCallback(frames.addAll);
  // Android has no environment to pass settings in: "<mode> <count> <folder>"
  // is read from bench.txt in the app's files folder instead.
  final config = Platform.isAndroid
      ? (await File('${(await getApplicationSupportDirectory()).path}/bench.txt').readAsString())
            .trim()
            .split(' ')
      : [
          Platform.environment['BENCH']!,
          Platform.environment['BENCH_N'] ?? '10000',
          Platform.environment['BENCH_DIR']!,
        ];
  final [mode, count, dir] = config;
  final n = int.parse(count);
  if (mode == 'startup') {
    // The steps main() waits for before the first frame.
    final sw = Stopwatch()..start();
    Future<void> step(String name, Future<void> Function() body) async {
      sw.reset();
      await body();
      out('startup, $name: ${ms(sw.elapsedMicroseconds)} ms');
    }

    await step('audio session', () async {
      await (await AudioSession.instance).configure(const AudioSessionConfiguration.music());
    });
    if (Platform.isAndroid) {
      await step('media controls', () => AudioService.init(builder: BaseAudioHandler.new));
    }
    await step('folders', LibraryService.restoreFolders);
    await step('settings', () async {
      await TagPadSettings().load();
      await ThemeSettings().load();
      await SavedMixes().load();
      await SetupScreen.isDone();
    });
    for (final f in (await LibraryService.listAudioFiles(dir)).take(12)) {
      await step('cover colours of one song', () => CoverColors.of(f));
    }
    exit(0);
  }

  final player = QueuePlayer();
  final library = LibraryStore();
  final mix = MixState(library: library);

  if (mode == 'read') {
    final sw = Stopwatch()..start();
    final paths = await LibraryService.listAudioFiles(dir);
    out('list ${paths.length} files: ${ms(sw.elapsedMicroseconds)} ms');
    for (final n in [1, 4, 8]) {
      final it = paths.take(2000).iterator;
      sw.reset();
      await Future.wait([
        for (var i = 0; i < n; i++)
          () async {
            while (it.moveNext()) {
              await LibraryService.loadSongFromPath(it.current);
            }
          }(),
      ]);
      out('read 2000 songs, $n at a time: ${ms(sw.elapsedMicroseconds)} ms');
    }
    sw.reset();
    for (final f in paths) {
      await FileStat.stat(f);
    }
    out('stat ${paths.length}: ${ms(sw.elapsedMicroseconds)} ms');
    exit(0);
  }

  runApp(InstantPlaylistApp(queuePlayer: player, libraryStore: library, mixState: mix));
  await Future<void>.delayed(const Duration(seconds: 1));

  if (mode == 'scan') {
    int? first;
    final sw = Stopwatch()..start();
    library.addListener(() {
      if (library.songs.isNotEmpty) first ??= sw.elapsedMicroseconds;
    });
    await measure('scan', () => library.addFolder(dir));
    out('scan first songs at ${ms(first!)} ms, songs ${library.songs.length}');
    await measure('rescan (app resumed)', library.rescanFolders);
    exit(0);
  }

  final tags = ['chill', 'rain', for (var i = 0; i < 38; i++) 'tag $i'];
  final r = math.Random(1);
  final files = (await LibraryService.listAudioFiles(dir)).take(mode == 'race' ? 9 : n).toList();
  library.addSongs([
    for (final (i, f) in files.indexed)
      Song(filePath: f, title: 'Song number $i', artist: 'Artist ${i % 400}', tags: {
        for (var k = r.nextInt(4); k > 0; k--) tags[r.nextInt(tags.length)],
      }),
  ]);

  Future<void> playing() async {
    while (!(player.isPlaying && player.position > Duration.zero)) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  if (mode == 'tap') {
    await measure('tap a song (first play)', () async {
      unawaited(player.setQueue(library.songs, startIndex: n ~/ 2));
      await playing();
    });
    await measure('tap another song', () async {
      final want = library.songs[n ~/ 3].filePath;
      final done = player.setQueue(library.songs, startIndex: n ~/ 3);
      await done;
      while (player.currentSong?.filePath != want) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      await playing();
    });
    await measure('next', () async {
      await player.next();
      await playing();
    });
    if (Platform.isAndroid) await measure('shuffle on', () => player.setShuffle(true));
    if (Platform.isAndroid) await measure('shuffle off', () => player.setShuffle(false));
    await measure('pause', player.pause);
    exit(0);
  }

  if (mode == 'advance') {
    // Songs moving on by themselves (use songs a few seconds long), over the
    // point where a long queue gets its next songs. "count" is the queue.
    await player.setQueue(library.songs, startIndex: 100);
    await playing();
    final heard = <int>[];
    final at = {for (final (i, s) in library.songs.indexed) s.filePath: i};
    player.addListener(() {
      final i = at[player.currentSong?.filePath];
      if (i != null && (heard.isEmpty || heard.last != i)) heard.add(i);
    });
    for (var i = 0; i < 45; i++) {
      await player.next();
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    final skippedTo = heard.last;
    await Future<void>.delayed(const Duration(seconds: 25));
    final jumps = [
      for (var i = 1; i < heard.length; i++)
        if (heard[i] != heard[i - 1] + 1) '${heard[i - 1]} to ${heard[i]}',
    ];
    out('advance: skipped to $skippedTo, then played by itself to ${heard.last}; jumps: $jumps; playing: ${player.isPlaying}');
    exit(0);
  }

  if (mode == 'probe') {
    // Suspects that turned out small enough to leave alone.
    void time(String name, void Function() body) {
      final sw = Stopwatch()..start();
      for (var i = 0; i < 10; i++) {
        body();
      }
      out('$name: ${ms(sw.elapsedMicroseconds / 10)} ms');
    }

    final songs = library.songs;
    time('search one letter typed', () {
      bool has(String? t) => t != null && t.toLowerCase().contains('zq');
      songs.where((s) => has(s.title) || has(s.artist) || s.tags.any(has)).toList();
    });
    time('filter for one fader', () {
      applyFilters(songs, [FilterSwitch(tag: 'chill'), FilterSwitch(tag: 'rain')]);
    });
    final analysis = {
      for (final s in songs) s.filePath: {'bpm': 120.5, 'energy': 0.41, 'loudness': -9.2, 'vocals': 0.3},
    };
    time('save sound analysis of every song', () => jsonEncode(analysis));
    final tracks = [
      for (final s in songs)
        AppleMusicTrack.fromMap({'id': s.filePath, 'title': s.title, 'artist': s.artist, 'isrc': 'X', 'genres': ['Pop'], 'year': 2020}),
    ];
    time('save the Apple Music song list', () => jsonEncode([for (final t in tracks) t.toJson()]));
    for (final f in [MixState.fadersFrom(any: tags.take(1).toList()), MixState.fadersFrom(any: tags.take(6).toList())]) {
      await measure('fader moves, ${f.length} in use', () async {
        for (var i = 0; i < 10; i++) {
          mix.apply(f);
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      });
    }
    exit(0);
  }

  if (mode == 'delete') {
    // Deleting a tag from every song that has it. Writes to the files.
    final having = library.songCountWithTag('rain');
    await measure('delete a tag from $having songs', () => library.deleteTag('rain'));
    exit(0);
  }

  if (mode == 'tag') {
    // Tap to shown on screen, and to saved. Writes to the files.
    for (final (i, f) in files.take(3).indexed) {
      await Future<void>.delayed(const Duration(seconds: 1));
      int? shown;
      final sw = Stopwatch()..start();
      void listen() => shown ??= sw.elapsedMicroseconds;
      library.addListener(listen);
      await library.setTags(library.songs[i], {'chill', 'new $i'});
      out('tap a tag, ${File(f).lengthSync() >> 20} MB file: shown after ${ms(shown!)} ms, saved after ${ms(sw.elapsedMicroseconds)} ms');
      library.removeListener(listen);
    }
    exit(0);
  }

  if (mode == 'race') {
    // Two tags tapped quickly: each tap adds to the tags on screen at the time.
    for (final path in files) {
      Song now() => library.songs.firstWhere((s) => s.filePath == path);
      await library.setTags(now(), {'start'});
      final size = File(path).lengthSync();
      Future<void> tap(String tag) => library
          .setTags(now(), {...now().tags, tag})
          .catchError((Object e) => out('write failed: $e'));
      final first = tap('one');
      await Future<void>.delayed(Duration(milliseconds: n));
      await (first, tap('two')).wait;
      final saved = await LibraryService.loadSongFromPath(path);
      out('two taps $n ms apart, ${size >> 20} MB file (now ${File(path).lengthSync() >> 20} MB): on screen ${now().tags}, in the file ${saved.tags}');
    }
    exit(0);
  }

  // ui: rebuild cost of ordinary taps with a library of n songs.
  await player.setQueue(library.songs.take(50).toList());
  await playing();
  await measure('10x pause/play', () async {
    for (var i = 0; i < 10; i++) {
      await player.togglePlayPause();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  });
  await measure('10x move a fader', () async {
    mix.toggleTag('chill');
    for (var i = 0; i < 10; i++) {
      mix.cycle(mix.switches.first);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  });
  await player.setQueue(library.songs.take(50).toList(), source: QueueSource.mix);
  mix.apply([(tag: 'chill', position: SwitchPosition.require)]);
  await Future<void>.delayed(const Duration(seconds: 3));
  await measure('move a fader while a mix plays', () async {
    mix.apply([(tag: 'rain', position: SwitchPosition.neutral)]);
    await player.updateMixQueue([for (final s in library.songs) if (s.tags.contains('rain')) s]);
  });
  exit(0);
}
