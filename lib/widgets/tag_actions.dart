import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/song.dart';
import '../state/library_store.dart';

/// Tag editing shared by the Quick Tag and Player tabs.

/// Saves [tags] to [song]'s file, showing a snackbar if the write fails.
/// Returns whether it worked.
Future<bool> saveTags(BuildContext context, Song song, Set<String> tags) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await context.read<LibraryStore>().setTags(song, tags);
    return true;
  } on TagWriteException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

/// Adds a tag typed into one of the inline "New tag" fields to [song].
/// Blank input is ignored.
Future<void> addNewTag(BuildContext context, Song song, String name) async {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return;
  HapticFeedback.selectionClick();
  await saveTags(context, song, {...song.tags, trimmed});
}

/// Tags can change while a song plays; read the current value from the
/// library, not the (possibly stale) queued copy.
Song currentLibraryCopy(LibraryStore libraryStore, Song playing) {
  return libraryStore.songs.firstWhere(
    (s) => s.filePath == playing.filePath,
    orElse: () => playing,
  );
}

/// Removes [tag] from [song], then offers to put it back for a few seconds.
Future<void> removeTagWithUndo(BuildContext context, Song song, String tag) async {
  final messenger = ScaffoldMessenger.of(context);
  final libraryStore = context.read<LibraryStore>();
  HapticFeedback.lightImpact();
  final saved = await saveTags(context, song, {...song.tags}..remove(tag));
  if (!saved || !song.tags.contains(tag)) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('Removed "$tag"'),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            HapticFeedback.selectionClick();
            final latest = currentLibraryCopy(libraryStore, song);
            try {
              await libraryStore.setTags(latest, {...latest.tags, tag});
            } on TagWriteException catch (e) {
              messenger.showSnackBar(SnackBar(content: Text(e.message)));
            }
          },
        ),
      ),
    );
}
