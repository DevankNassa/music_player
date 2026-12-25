import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/state/library_store.dart';

void main() {
  const path = '/music/a.mp3';

  /// Saves waiting to finish, in the order they started.
  late List<({Set<String> tags, Completer<void> done})> saves;

  /// The tags in the file.
  late Set<String> onDisk;
  late LibraryStore library;

  Set<String> shown() => library.songs.single.tags;
  Future<void> tap(String tag) => library.setTags(library.songs.single, {...shown(), tag});

  setUp(() {
    saves = [];
    onDisk = {'old'};
    library = LibraryStore(
      writeFile: (_, change) async {
        final done = Completer<void>();
        final tags = change.applyTo(onDisk);
        saves.add((tags: tags, done: done));
        await done.future;
        return onDisk = tags;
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

  test('tags another device put in the file are kept, and show up', () async {
    onDisk = {'old', 'from laptop'};
    final save = tap('chill');
    await pumpEventQueue();
    saves[0].done.complete();
    await save;
    expect(onDisk, {'old', 'from laptop', 'chill'});
    expect(shown(), onDisk);
  });

  test('quick taps made from the same old copy of a song are both kept', () async {
    final before = library.songs.single;
    final first = library.setTags(before, {...before.tags, 'chill'});
    final second = library.setTags(before, {...before.tags, 'rain'});
    await pumpEventQueue();
    saves[0].done.complete();
    await first;
    await pumpEventQueue();
    saves[1].done.complete();
    await second;
    expect(onDisk, {'old', 'chill', 'rain'});
    expect(shown(), onDisk);
  });

  test('adding a tag and taking it off again while saving ends without it', () async {
    final first = tap('chill');
    final now = library.songs.single;
    final second = library.setTags(now, {...now.tags}..remove('chill'));
    await pumpEventQueue();
    saves[0].done.complete();
    await first;
    await pumpEventQueue();
    saves[1].done.complete();
    await second;
    expect(onDisk, {'old'});
    expect(shown(), {'old'});
  });
}
