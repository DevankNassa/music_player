import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/state/library_store.dart';
import 'package:insta_playlist/state/saved_mixes.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('leftover_fixes');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => p.join(root.path, 'app'),
    );
  });
  tearDown(() => root.deleteSync(recursive: true));

  test("a mix can't take another mix's name", () {
    final mixes = SavedMixes();
    final gym = mixes.save('Gym', const []);
    mixes.save('Road trip', const []);
    expect(mixes.rename(gym, 'road  TRIP'), isFalse);
    expect(mixes.byId(gym.id)!.name, 'Gym');
    expect(mixes.rename(gym, 'gym'), isTrue);
    expect(mixes.byId(gym.id)!.name, 'gym');
  });

  test("a tag that couldn't be removed everywhere isn't reported as deleted", () async {
    var broken = true;
    final library = LibraryStore(
      writeFile: (path, change) async => broken ? throw 'read only' : change.applyTo({'chill'}),
    )..addSongs([Song(filePath: '/music/a.mp3', title: 'a', tags: {'chill'})]);
    final deleted = <String>[];
    library.tagDeleted.listen(deleted.add);
    expect(await library.deleteTag('chill'), 1);
    await pumpEventQueue();
    expect(deleted, isEmpty);
    broken = false;
    expect(await library.deleteTag('chill'), 0);
    await pumpEventQueue();
    expect(deleted, ['chill']);
  });

  group('folders', () {
    late Directory music;
    late LibraryStore library;
    setUp(() {
      music = Directory(p.join(root.path, 'music'))..createSync();
      File(p.join(music.path, 'a.mp3')).writeAsStringSync('not really a song');
      library = LibraryStore();
    });
    tearDown(() => library.dispose());

    test('is listed while it is being read, and a rescan then loses nothing', () async {
      final adding = library.addFolder(music.path);
      expect(library.watchedFolders, [music.path]);
      await Future.wait([adding, library.rescanFolders(), library.rescanFolders()]);
      expect(library.songs, hasLength(1));
    });

    test('removed while it is being read stays removed', () async {
      final adding = library.addFolder(music.path);
      final removing = library.removeFolder(music.path);
      await Future.wait([adding, removing]);
      expect(library.watchedFolders, isEmpty);
      expect(library.songs, isEmpty);
    });

    test('a renamed file is noticed', () async {
      await library.addFolder(music.path);
      File(p.join(music.path, 'a.mp3')).renameSync(p.join(music.path, 'b.mp3'));
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(library.songs.map((s) => s.title), ['b']);
    }, skip: Platform.isLinux ? null : 'watches a real folder');
  });
}
