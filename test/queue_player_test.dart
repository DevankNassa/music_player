import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/state/queue_player.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

import 'fake_audio.dart';

Song _song(String name) => Song(filePath: '/music/$name.mp3', title: name);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => JustAudioPlatform.instance = FakeAudioPlatform());

  final a = _song('a'), b = _song('b'), c = _song('c'), d = _song('d'), e = _song('e');

  List<String> titlesOf(QueuePlayer player) => [for (final s in player.queue) s.title];

  Future<QueuePlayer> playing(List<Song> queue, int start, QueueSource source) async {
    final player = QueuePlayer();
    await player.setQueue(queue, startIndex: start, source: source);
    await pumpEventQueue();
    return player;
  }

  test('a Mix queue follows new results around the playing song', () async {
    final player = await playing([a, b, c], 1, QueueSource.mix);
    expect(player.currentSong?.title, 'b');

    await player.updateMixQueue([d, b, e, a]);
    await pumpEventQueue();
    expect(titlesOf(player), ['d', 'b', 'e', 'a']);
    expect(player.currentSong?.title, 'b');
    expect(player.queueIndex, 1);
  });

  test('if the playing song drops out, it finishes and the new results follow', () async {
    final player = await playing([a, b, c], 1, QueueSource.mix);

    await player.updateMixQueue([d, e]);
    await pumpEventQueue();
    expect(titlesOf(player), ['b', 'd', 'e']);
    expect(player.currentSong?.title, 'b');
    expect(player.hasPrevious, isFalse);
  });

  test('a shuffled queue keeps its order when the Mix changes', () async {
    final player = QueuePlayer();
    await player.setQueue([c, a, d, b], startIndex: 1, source: QueueSource.mix, shuffled: true);
    await pumpEventQueue();

    // The same songs, in library order.
    await player.updateMixQueue([a, b, c, d]);
    await pumpEventQueue();
    expect(titlesOf(player), ['c', 'a', 'd', 'b']);

    // One leaves and one joins, after the playing song.
    await player.updateMixQueue([a, b, c, e]);
    await pumpEventQueue();
    expect(titlesOf(player)..remove('e'), ['c', 'a', 'b']);
    expect(titlesOf(player).indexOf('e'), greaterThan(1));
    expect(player.currentSong?.title, 'a');
  });

  test('no matches leaves just the playing song', () async {
    final player = await playing([a, b, c], 2, QueueSource.mix);

    await player.updateMixQueue([]);
    await pumpEventQueue();
    expect(titlesOf(player), ['c']);
    expect(player.hasNext, isFalse);
  });

  test('a Library queue ignores Mix changes', () async {
    final player = await playing([a, b, c], 0, QueueSource.library);

    await player.updateMixQueue([d]);
    await pumpEventQueue();
    expect(titlesOf(player), ['a', 'b', 'c']);
  });

  test('next and previous move through the queue', () async {
    final player = await playing([a, b, c], 0, QueueSource.library);
    await player.next();
    await pumpEventQueue();
    expect(player.currentSong?.title, 'b');
    await player.previous();
    await pumpEventQueue();
    expect(player.currentSong?.title, 'a');
  });

  test('next and previous still move on while one song repeats', () async {
    final player = await playing([a, b, c], 1, QueueSource.library);
    await player.cycleLoopMode();
    await player.cycleLoopMode();
    await pumpEventQueue();
    await player.next();
    await pumpEventQueue();
    expect(player.currentSong?.title, 'c');
    await player.previous();
    await player.previous();
    await pumpEventQueue();
    expect(player.currentSong?.title, 'a');
  });
}
