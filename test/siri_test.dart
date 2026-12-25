import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/state/library_store.dart';
import 'package:insta_playlist/state/mix_state.dart';
import 'package:insta_playlist/state/queue_player.dart';
import 'package:insta_playlist/state/saved_mixes.dart';
import 'package:insta_playlist/state/siri_controller.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

import 'fake_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => JustAudioPlatform.instance = FakeAudioPlatform());

  (LibraryStore, SiriController, Completer<void>) starting() {
    final library = LibraryStore();
    final loaded = Completer<void>();
    final siri = SiriController(
      library: library,
      player: QueuePlayer(),
      mix: MixState(library: library),
      savedMixes: SavedMixes(),
      libraryLoaded: loaded.future,
    );
    unawaited(siri.start());
    return (library, siri, loaded);
  }

  test('Siri waits for the songs when it opened the app', () async {
    final (library, siri, loaded) = starting();
    final answer = siri.shuffleLibrary();
    await pumpEventQueue();
    library.addSongs([Song(filePath: '/a.mp3', title: 'a', tags: {'gym'})]);
    loaded.complete();
    expect(await answer, 'Shuffling 1 songs.');
    expect(await siri.playMix(any: ['gym']), startsWith('Playing'));
  });

  testWidgets('after ten seconds it says the music is still loading', (tester) async {
    final (_, siri, _) = starting();
    String? answer;
    unawaited(siri.shuffleLibrary().then((a) => answer = a));
    await tester.pump(const Duration(seconds: 9));
    expect(answer, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(answer, contains('still loading'));
  });
}
