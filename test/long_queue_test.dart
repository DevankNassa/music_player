import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/state/queue_player.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

import 'fake_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => JustAudioPlatform.instance = FakeAudioPlatform());

  List<Song> songs(int n, [String prefix = 's']) => [
    for (var i = 0; i < n; i++) Song(filePath: '/music/$prefix$i.mp3', title: '$prefix$i'),
  ];
  final library = songs(2000);

  Future<QueuePlayer> play(
    List<Song> queue, {
    int start = 0,
    QueueSource source = QueueSource.library,
    QueuePlayer? on,
  }) async {
    final player = on ?? QueuePlayer();
    await player.setQueue(queue, startIndex: start, source: source);
    await pumpEventQueue();
    return player;
  }

  Future<void> next(QueuePlayer p) => p.next().then((_) => pumpEventQueue());
  Future<void> previous(QueuePlayer p) => p.previous().then((_) => pumpEventQueue());

  /// The player's own idea of where it is matches the song playing.
  void check(QueuePlayer p, String title) {
    expect(p.currentSong?.title, title);
    expect(p.queue[p.queueIndex].title, title);
  }

  test('starts anywhere, and shows the whole queue', () async {
    for (final start in [0, 5, 1000, 1999]) {
      final p = await play(library, start: start);
      check(p, 's$start');
      expect(p.queueLength, 2000);
      expect(p.playOrderIndex, start);
      expect(p.hasPrevious, start > 0);
      expect(p.hasNext, start < 1999);
    }
  });

  test('plays on to the very end, and no further', () async {
    final p = await play(library, start: 1700);
    for (var i = 1701; i < 2000; i++) {
      expect(p.hasNext, isTrue);
      await next(p);
      check(p, 's$i');
    }
    expect(p.hasNext, isFalse);
    await next(p);
    check(p, 's1999');
  });

  test('goes back past the songs the player was given', () async {
    final p = await play(library, start: 60);
    for (var i = 59; i >= 0; i--) {
      await previous(p);
      check(p, 's$i');
    }
    expect(p.hasPrevious, isFalse);
  });

  test('shuffle plays every song once, the playing one first', () async {
    final p = await play(library.take(700).toList(), start: 300);
    await p.setShuffle(true);
    await pumpEventQueue();
    expect(p.shuffle, isTrue);
    check(p, 's300');
    expect(p.playOrderIndex, 0);
    final heard = [p.currentSong!.title];
    while (p.hasNext) {
      await next(p);
      heard.add(p.currentSong!.title);
      expect(p.playOrderIndex, heard.length - 1);
    }
    expect(heard, hasLength(700));
    expect(heard.toSet(), hasLength(700));
    expect(heard.take(20), isNot([for (var i = 300; i < 320; i++) 's$i']));

    // Off: the list order again, from the playing song.
    final last = int.parse(heard.last.substring(1));
    await p.setShuffle(false);
    await pumpEventQueue();
    check(p, 's$last');
    expect(p.playOrderIndex, last);
  });

  test('repeat: the queue goes round, one song stays, off ends', () async {
    final p = await play(library, start: 1990);
    await p.cycleLoopMode();
    await pumpEventQueue();
    expect(p.loopMode, LoopMode.all);
    for (var i = 1991; i < 2150; i++) {
      await next(p);
      check(p, 's${i % 2000}');
    }
    await play(library, on: p);
    expect(p.loopMode, LoopMode.all);
    await previous(p);
    check(p, 's1999');

    await p.cycleLoopMode();
    expect(p.loopMode, LoopMode.one);
    await previous(p);
    check(p, 's1998');
    await next(p);
    check(p, 's1999');

    await p.cycleLoopMode();
    await pumpEventQueue();
    expect(p.loopMode, LoopMode.off);
    expect(p.hasNext, isFalse);
  });

  test('shuffle and repeat carry over between short and long queues', () async {
    final p = await play(library.take(10).toList());
    await p.setShuffle(true);
    await p.cycleLoopMode();
    await play(library, start: 7, on: p);
    expect((p.shuffle, p.loopMode), (true, LoopMode.all));
    check(p, 's7');
    expect(p.playOrderIndex, 0);
    await play(library.take(10).toList(), start: 3, on: p);
    expect((p.shuffle, p.loopMode, p.queueLength), (true, LoopMode.all, 10));
    expect(p.currentSong?.title, 's3');
  });

  group('a playing Mix', () {
    test('grows long, follows changes, and shrinks again', () async {
      final p = await play(library.take(10).toList(), start: 4, source: QueueSource.mix);
      await p.updateMixQueue(library);
      await pumpEventQueue();
      check(p, 's4');
      expect((p.queueLength, p.queueIndex), (2000, 4));
      await next(p);
      check(p, 's5');
      await previous(p);
      await previous(p);
      check(p, 's3');

      // Only even songs: 3 drops out, finishes, then they play from the top.
      final even = [for (var i = 0; i < 2000; i += 2) library[i]];
      await p.updateMixQueue(even);
      await pumpEventQueue();
      check(p, 's3');
      expect(p.queueLength, 1001);
      expect(p.hasPrevious, isFalse);
      await next(p);
      check(p, 's0');
      await next(p);
      check(p, 's2');

      await p.updateMixQueue([library[8], library[2], library[6]]);
      await pumpEventQueue();
      check(p, 's2');
      expect([for (final s in p.queue) s.title], ['s8', 's2', 's6']);
      await previous(p);
      check(p, 's8');
      expect(p.hasPrevious, isFalse);
      await next(p);
      await next(p);
      check(p, 's6');
      expect(p.hasNext, isFalse);

      await p.updateMixQueue([]);
      await pumpEventQueue();
      check(p, 's6');
      expect(p.queueLength, 1);
    });

    test('ignores changes when a Library queue plays', () async {
      final p = await play(library);
      await p.updateMixQueue(songs(3, 'x'));
      await pumpEventQueue();
      expect(p.queueLength, 2000);
    });
  });

  test('the last of several quick taps wins', () async {
    final p = QueuePlayer();
    final taps = [for (final i in [10, 900, 1500]) p.setQueue(library, startIndex: i)];
    await Future.wait(taps);
    await pumpEventQueue();
    check(p, 's1500');
    expect(p.playOrderIndex, 1500);
  });

  test('switching to Apple Music songs and back', () async {
    TestDefaultBinaryMessengerBinding.instance;
    final p = await play(library, start: 1200, source: QueueSource.mix);
    final apple = Song.appleMusic(id: '1', title: 'apple');
    await p.updateMixQueue([library[1200], apple]);
    await pumpEventQueue();
    expect(p.canShuffleAndRepeat, isFalse);
    check(p, 's1200');
    expect(p.queueLength, 2);
    await play(library, start: 40, on: p);
    check(p, 's40');
    expect((p.queueLength, p.canShuffleAndRepeat), (2000, true));
  });
}
