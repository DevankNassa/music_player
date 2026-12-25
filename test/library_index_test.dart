import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/services/library_index.dart';
import 'package:insta_playlist/state/library_store.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root, music, cache;

  File write(String name, [String text = 'x']) =>
      File(p.join(music.path, name))..parent.createSync(recursive: true)..writeAsStringSync(text);

  /// Scans and "reads" whatever the index didn't know. Returns what was read.
  Future<List<String>> launch({bool builtIn = false}) async {
    final index = LibraryIndex(music.path, builtIn: builtIn);
    final (:files, :upToDate) = await index.scan();
    final read = <String>[];
    for (final f in files.where((f) => f.song == null)) {
      final name = p.relative(f.path, from: music.path);
      read.add(name);
      f.song = Song(filePath: f.path, title: 'T $name', artist: null, tags: {'chill', 'été'});
    }
    expect(upToDate, read.isEmpty);
    if (!upToDate) await index.save(files);
    return read..sort();
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync('index_test');
    music = Directory(p.join(root.path, 'music'))..createSync();
    cache = Directory(p.join(root.path, 'cache'));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => cache.path,
    );
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('only new and changed files are read again', () async {
    write('a.mp3');
    write('sub/b.flac');
    write('cover.jpg');
    expect(await launch(), ['a.mp3', 'sub/b.flac']);
    expect(await launch(), isEmpty);

    write('c.mp3');
    write('a.mp3', 'longer');
    expect(await launch(), ['a.mp3', 'c.mp3']);
    expect(await launch(), isEmpty);

    final files = (await LibraryIndex(music.path).scan()).files;
    final b = files.firstWhere((f) => f.path.endsWith('b.flac')).song!;
    expect((b.filePath, b.title, b.artist), (p.join(music.path, 'sub/b.flac'), 'T sub/b.flac', null));
    expect(b.tags, {'chill', 'été'});
  });

  test('an edit that keeps the size and the modified time is still noticed', () async {
    final a = write('a.mp3', 'one');
    final modified = a.lastModifiedSync();
    await launch();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    a
      ..writeAsStringSync('two')
      ..setLastModifiedSync(modified);
    expect(await launch(), ['a.mp3']);
  });

  test('a deleted song leaves the index', () async {
    write('a.mp3');
    final b = write('b.mp3');
    await launch();
    b.deleteSync();
    final scan = await LibraryIndex(music.path).scan();
    expect(scan.files, hasLength(1));
    expect(scan.upToDate, isFalse);
  });

  test('a damaged or deleted index just means reading everything', () async {
    write('a.mp3');
    await launch();
    final index = cache.listSync().whereType<File>().single;
    for (final text in ['', '{"version":1', '[]', '{"version":99}', 'null']) {
      index.writeAsStringSync(text);
      expect(await launch(), ['a.mp3'], reason: text);
    }
    cache.deleteSync(recursive: true);
    expect(await launch(), ['a.mp3']);
  });

  test("the app's own folder is known after an update moves it", () async {
    write('a.mp3');
    expect(await launch(builtIn: true), ['a.mp3']);
    music = music.renameSync(p.join(root.path, 'moved'));
    expect(await launch(builtIn: true), isEmpty);
  });

  test('a missing folder is empty', () async {
    music.deleteSync();
    expect((await LibraryIndex(music.path).scan()).files, isEmpty);
  });

  /// addFolder saves the index in the background.
  Future<void> saved() => Future<void>.delayed(const Duration(milliseconds: 300));

  test('the library fills in, keeps the folder order, and skips the index when it must', () async {
    for (var i = 0; i < 60; i++) {
      write('$i.mp3');
    }
    // No tag reader in tests: files are unreadable, so nothing is remembered
    // and each song goes by its file name.
    final first = LibraryStore();
    await first.addFolder(music.path);
    await saved();
    expect(first.songs, hasLength(60));
    expect(first.isScanning, isFalse);
    final order = [for (final s in first.songs) s.filePath];

    // Everything known but five, in the middle of the folder.
    final index = LibraryIndex(music.path);
    final files = (await index.scan()).files;
    for (final (i, f) in files.indexed) {
      if (i < 20 || i >= 25) f.song = Song(filePath: f.path, title: 'known');
    }
    await index.save(files);
    final second = LibraryStore();
    await second.addFolder(music.path);
    await saved();
    expect([for (final s in second.songs) s.filePath], order);
    expect(second.songs.where((s) => s.title == 'known'), hasLength(55));

    // The cache folder can't be written to.
    cache.deleteSync(recursive: true);
    File(cache.path).writeAsStringSync('in the way');
    final third = LibraryStore();
    await third.addFolder(music.path);
    await saved();
    expect(third.songs, hasLength(60));
  });
}
