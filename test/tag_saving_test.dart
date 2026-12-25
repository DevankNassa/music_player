import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/state/library_store.dart';

void main() {
  const path = '/music/a.mp3';

  /// Saves waiting to finish, in the order they started.
  late List<({Set<String> tags, Completer<void> done})> saves;
  late LibraryStore library;

  Set<String> shown() => library.songs.single.tags;
  Future<void> tap(String tag) => library.setTags(library.songs.single, {...shown(), tag});

  setUp(() {
    saves = [];
    library = LibraryStore(
      writeFile: (_, tags) {
        final done = Completer<void>();
        saves.add((tags: tags, done: done));
        return done.future;
      },
    )..addSongs([Song(filePath: path, title: 'a', tags: {'old'})]);
  });

  test('a tag shows before the file is saved', () {
    unawaited(tap('chill'));
    expect(shown(), {'old', 'chill'});
  });

  test('two quick taps keep both tags and never save at the same time', () async {
    final first = tap('chill');
    final second = tap('rain');
    await pumpEventQueue();
    expect(saves, hasLength(1));
    saves[0].done.complete();
    await first;
    await pumpEventQueue();
    expect(saves, hasLength(2));
    expect(saves[1].tags, {'old', 'chill', 'rain'});
    saves[1].done.complete();
    await second;
    expect(shown(), {'old', 'chill', 'rain'});
  });

  test("tags go back when the file can't be saved", () async {
    final save = tap('chill');
    final failed = expectLater(save, throwsA(isA<TagWriteException>()));
    await pumpEventQueue();
    saves[0].done.completeError('read only');
    await failed;
    expect(shown(), {'old'});
  });

  test('a failed save does not undo the tap after it', () async {
    final failed = expectLater(tap('chill'), throwsA(isA<TagWriteException>()));
    final second = tap('rain');
    await pumpEventQueue();
    saves[0].done.completeError('busy');
    await failed;
    await pumpEventQueue();
    expect(shown(), {'old', 'chill', 'rain'});
    saves[1].done.complete();
    await second;
    expect(shown(), {'old', 'chill', 'rain'});
  });

  test('when the later save fails, the tags of the one that worked stay', () async {
    final first = tap('chill');
    final failed = expectLater(tap('rain'), throwsA(isA<TagWriteException>()));
    await pumpEventQueue();
    saves[0].done.complete();
    await first;
    await pumpEventQueue();
    saves[1].done.completeError('disk full');
    await failed;
    expect(shown(), {'old', 'chill'});
  });
}
