import 'dart:convert';
import 'dart:io';

import 'package:audiotags/audiotags.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/services/library_service.dart';
import 'package:insta_playlist/services/tag_service.dart';
import 'package:insta_playlist/state/library_store.dart';
import 'package:path/path.dart' as p;

/// Saves tags to real files with the real tag library. It has to be found by
/// name, so run with:
///
///   LD_LIBRARY_PATH=third_party/audiotags/linux flutter test
///
/// Without that these tests are skipped.
final _hasLibrary =
    Platform.environment['LD_LIBRARY_PATH']?.contains('audiotags') ?? false;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root, music;

  setUp(() {
    root = Directory.systemTemp.createTempSync('tag_files_test');
    music = Directory(p.join(root.path, 'music'))..createSync();
    for (final song in Directory('test/songs').listSync().whereType<File>()) {
      song.copySync(p.join(music.path, p.basename(song.path)));
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => p.join(root.path, 'app'),
    );
  });
  tearDown(() => root.deleteSync(recursive: true));

  String song(String name) => p.join(music.path, name);
  bool holds(String path, String text) =>
      latin1.decode(File(path).readAsBytesSync()).contains(text);

  group('saving tags', skip: _hasLibrary ? null : 'needs the tag library', () {
    for (final name in [
      'song.mp3',
      'song.flac',
      'song.ogg',
      'song.opus',
      'song.wav',
      'index-at-end.m4a',
      'index-at-start.m4a',
    ]) {
      test('$name keeps everything else, save after save', () async {
        final path = song(name);
        final before = (await AudioTags.read(path))!;
        expect(TagService.extractTags(before), {'Rock', 'Pop'});
        // Details the app has no field for.
        final others = [
          'USABC1234567',
          if (name == 'song.mp3') ...['Comp', '1997-05-21', 'MyThing', 'musicbrainz'],
          if (name == 'song.flac') ...['Comp', '1997-05-21', 'weird', 'Second'],
          if (name.startsWith('index')) ...['Comp', '1997-05-21'],
        ];
        expect(others.where((o) => !holds(path, o)), isEmpty);

        for (final add in ['chill', 'a much longer tag than the ones before', 'été', 'z']) {
          await TagService.changeTags(path, TagChange(add: {add}));
        }
        await TagService.changeTags(path, const TagChange(remove: {'z', 'Rock'}));

        final after = (await AudioTags.read(path))!;
        expect(TagService.extractTags(after), {
          'Pop',
          'chill',
          'a much longer tag than the ones before',
          'été',
        });
        expect(
          (after.title, after.trackArtist, after.year, after.trackNumber, after.duration),
          (before.title, before.trackArtist, before.year, before.trackNumber, before.duration),
        );
        expect([for (final x in after.pictures) x.bytes], [for (final x in before.pictures) x.bytes]);
        expect(others.where((o) => !holds(path, o)), isEmpty);
        expect(music.listSync(), hasLength(7), reason: 'no temporary files left behind');
      });
    }

    test("a save that fails leaves the song's bytes alone", () async {
      final path = song('song.mp3');
      final before = File(path).readAsBytesSync();
      await expectLater(
        TagService.changeTags(
          path,
          const TagChange(add: {'chill'}),
          replace: (_, _) async => throw const FileSystemException('disk full'),
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(File(path).readAsBytesSync(), before);
      expect(Directory(p.join(root.path, 'app')).listSync(), isEmpty);
    });

    test('a file that is not really a song is not touched', () async {
      final path = song('fake.mp3');
      File(path).writeAsStringSync('hello');
      try {
        await TagService.changeTags(path, const TagChange(add: {'chill'}));
      } catch (_) {}
      expect(holds(path, 'hello'), isTrue);
    });

    test('a tag added by another device survives a tap here, and a rescan shows it', () async {
      final library = LibraryStore();
      addTearDown(library.dispose);
      await library.addFolder(music.path);
      final path = song('song.flac');
      Set<String> shown() => library.songs.firstWhere((s) => s.filePath == path).tags;

      await TagService.changeTags(path, const TagChange(add: {'laptop'}));
      expect(shown(), {'Rock', 'Pop'});
      final stale = library.songs.firstWhere((s) => s.filePath == path);
      await library.setTags(stale, {...stale.tags, 'phone'});
      expect((await LibraryService.readSong(path)).song.tags, {'Rock', 'Pop', 'laptop', 'phone'});
      expect(shown(), {'Rock', 'Pop', 'laptop', 'phone'});

      await TagService.changeTags(path, const TagChange(remove: {'Rock'}));
      await library.rescanFolders();
      expect(shown(), {'Pop', 'laptop', 'phone'});
    });

    test('a rescan never brings back the tags from before a save', () async {
      final library = LibraryStore();
      addTearDown(library.dispose);
      await library.addFolder(music.path);
      final path = song('song.mp3');
      Song now() => library.songs.firstWhere((s) => s.filePath == path);
      for (var i = 0; i < 25; i++) {
        final save = library.setTags(now(), {...now().tags, 'n$i'});
        final rescan = Future<void>.delayed(Duration(milliseconds: i % 8), library.rescanFolders);
        await (save, rescan).wait;
        expect(now().tags, contains('n$i'));
      }
      expect(now().tags, hasLength(27));
    });

    test('a locked subfolder does not hide the other songs', () async {
      final locked = Directory(song('locked'))..createSync();
      Process.runSync('chmod', ['000', locked.path]);
      addTearDown(() => Process.runSync('chmod', ['755', locked.path]));
      final library = LibraryStore();
      addTearDown(library.dispose);
      await library.addFolder(music.path);
      expect(library.songs, hasLength(7));
    });
  });
}
