import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/state/library_store.dart';

void main() {
  Song song(String name, Set<String> tags) => Song(filePath: '/music/$name.mp3', title: name, tags: tags);
  Song apple(String id, Set<String> tags) => Song.appleMusic(id: id, title: id, tags: tags);

  test('songs, tags and counts follow every change', () async {
    final library = LibraryStore();
    expect(library.songs, isEmpty);
    expect(library.allTags, isEmpty);
    expect(library.songCountWithTag('chill'), 0);

    library.addSongs([
      song('a', {'chill', 'rain'}),
      song('b', {'chill'}),
    ]);
    expect(library.songs, hasLength(2));
    expect(library.fileSongs, hasLength(2));
    expect(library.allTags, {'chill', 'rain'});
    expect(library.songCountWithTag('chill'), 2);

    library.setAppleMusicSongs([
      apple('1', {'chill', 'gym'}),
    ]);
    expect(library.songs, hasLength(3));
    expect(library.fileSongs, hasLength(2));
    expect(library.allTags, {'chill', 'rain', 'gym'});
    expect(library.songCountWithTag('chill'), 3);

    await library.setTags(library.appleMusicSongs.single, {'party'});
    expect(library.allTags, {'chill', 'rain', 'party'});
    expect(library.songCountWithTag('gym'), 0);

    library.setAppleMusicSongs(const []);
    expect(library.allTags, {'chill', 'rain'});
  });

  test('listeners see the new songs, and lists already handed out stay as they were', () {
    final library = LibraryStore();
    final before = library.songs;
    int? seen;
    library.addListener(() => seen = library.songs.length);
    library.addSongs([
      song('a', {'chill'}),
    ]);
    expect(seen, 1);
    expect(before, isEmpty);
  });
}
