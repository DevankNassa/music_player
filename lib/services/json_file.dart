import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// A small JSON file in the app support directory, the way the app keeps
/// its settings. Reads give null when there's nothing usable, and failed
/// writes are dropped, so a bad file just means defaults.
///
/// Some of these files are the only copy of something the user made (tags
/// on Apple Music songs, saved mixes), so:
/// - reads and writes of a file wait their turn;
/// - a write goes to a new file that's then swapped in whole, and the
///   version before it is kept as `.bak`;
/// - a file that can't be read is set aside as `.damaged`, never written
///   over, and the `.bak` is used instead.
class JsonFile {
  final String name;

  const JsonFile(this.name);

  /// The last read or write in line for each file.
  static final Map<String, Future<void>> _queues = {};

  /// Files that are there but couldn't be read or set aside.
  static final Set<String> _unread = {};

  Future<T> _inTurn<T>(Future<T> Function(File file) work) {
    final result = (_queues[name] ?? Future<void>.value()).then(
      (_) async => work(File(p.join((await getApplicationSupportDirectory()).path, name))),
    );
    _queues[name] = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<Object?> read() async {
    try {
      return await _inTurn((file) async {
        if (file.existsSync()) {
          try {
            return jsonDecode(await file.readAsString());
          } catch (_) {
            _unread.add(name);
            await file.rename('${file.path}.damaged');
            _unread.remove(name);
          }
        }
        final backup = File('${file.path}.bak');
        return backup.existsSync() ? jsonDecode(await backup.readAsString()) : null;
      });
    } catch (_) {
      return null;
    }
  }

  Future<void> write(Object? value) async {
    try {
      // Taken now: the caller may change it while this waits its turn.
      final json = jsonEncode(value);
      await _inTurn((file) async {
        await file.parent.create(recursive: true);
        final next = File('${file.path}.new');
        await next.writeAsString(json, flush: true);
        final damaged = _unread.contains(name);
        if (file.existsSync()) await file.rename('${file.path}.${damaged ? 'damaged' : 'bak'}');
        _unread.remove(name);
        await next.rename(file.path);
      });
    } catch (_) {}
  }
}
