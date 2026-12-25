import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/services/apple_services.dart';
import 'package:insta_playlist/services/json_file.dart';
import 'package:insta_playlist/state/apple_music_store.dart';
import 'package:insta_playlist/state/library_store.dart';

/// Plays CloudKit: one database shared by the "phones" in a test.
class _FakeCloud {
  final records = <String, Map<Object?, Object?>>{};
  bool offline = false;
  int uploaded = 0;

  Future<Object?> handle(MethodCall call) async {
    if (call.method == 'status') return 'available';
    if (offline) throw PlatformException(code: 'icloud', message: 'offline');
    if (call.method == 'fetchAll') return [...records.values];
    if (call.method == 'save') {
      final sent = ((call.arguments as Map)['records'] as List).cast<Map<Object?, Object?>>();
      expect(sent.length, lessThanOrEqualTo(400));
      uploaded += sent.length;
      for (final r in sent) {
        records[r['key']! as String] = r;
      }
    }
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory root;
  late _FakeCloud cloud;

  Song song(int i) => Song.appleMusic(id: '$i', title: 's$i', isrc: 'ISRC$i');

  setUp(() {
    root = Directory.systemTemp.createTempSync('cloud_test');
    cloud = _FakeCloud();
    debugPretendIOS = true;
    messenger
      ..setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => root.path,
      )
      ..setMockMethodCallHandler(const MethodChannel('insta_playlist/cloud_tags'), cloud.handle);
  });
  tearDown(() {
    debugPretendIOS = false;
    root.deleteSync(recursive: true);
  });

  Map<Object?, Object?> tagsOf(String key) => cloud.records[key]!;

  test('tags reach another phone, and a newer change wins', () async {
    final a = AppleMusicStore(LibraryStore());
    await a.syncFromCloud();
    await a.saveTags(song(1), {'chill'});
    await pumpEventQueue();
    expect(tagsOf('isrc:ISRC1')['tags'], ['chill']);

    // Another phone starts empty and must not overwrite anything.
    final b = AppleMusicStore(LibraryStore());
    await b.syncFromCloud();
    expect(cloud.uploaded, 1);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await b.saveTags(song(1), {'chill', 'rain'});
    await pumpEventQueue();
    await a.syncFromCloud();
    expect(tagsOf('isrc:ISRC1')['tags'], ['chill', 'rain']);
    expect(cloud.uploaded, 2, reason: 'nothing goes back up when both agree');
  });

  test('a change made offline goes up with the next sync', () async {
    final store = AppleMusicStore(LibraryStore());
    await store.syncFromCloud();
    await store.saveTags(song(1), {'chill'});
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 5));

    cloud.offline = true;
    await store.saveTags(song(1), {'rain'});
    await pumpEventQueue();
    expect(store.cloudError, 'offline');
    expect(tagsOf('isrc:ISRC1')['tags'], ['chill']);

    cloud.offline = false;
    await store.syncFromCloud();
    expect(store.cloudError, isNull);
    expect(tagsOf('isrc:ISRC1')['tags'], ['rain']);
  });

  test('taking off the last tag syncs too', () async {
    final store = AppleMusicStore(LibraryStore());
    await store.syncFromCloud();
    await store.saveTags(song(1), {'chill'});
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await store.saveTags(song(1), {});
    await pumpEventQueue();
    expect(tagsOf('isrc:ISRC1')['tags'], isEmpty);
  });

  test('tags from before sync existed go up in batches', () async {
    await const JsonFile('apple_music_tags.json').write({
      for (var i = 0; i < 950; i++) 'isrc:$i': {'tags': ['old'], 'modified': 1000 + i},
    });
    final store = AppleMusicStore(LibraryStore());
    await store.load();
    await store.syncFromCloud();
    expect(cloud.records.length, 950);
    expect(cloud.uploaded, 950);
  });

  test('deleting a tag from many Apple Music songs keeps their other tags', () async {
    final library = LibraryStore();
    final store = AppleMusicStore(library);
    await store.syncFromCloud();
    library.setAppleMusicSongs([
      for (var i = 0; i < 40; i++) song(i).copyWith(tags: {'keep', 'drop'}),
    ]);
    expect(await library.deleteTag('drop'), 0);
    final saved = await const JsonFile('apple_music_tags.json').read() as Map;
    expect(saved.length, 40);
    expect([for (final v in saved.values) (v as Map)['tags']], everyElement(['keep']));
  });
}
