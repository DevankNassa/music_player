import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// A small JSON file in the app support directory, the way the app keeps
/// its settings. Reads give null when the file is missing or unreadable,
/// and failed writes are dropped, so a bad file just means defaults.
class JsonFile {
  final String name;

  const JsonFile(this.name);

  Future<File> _file() async => File(p.join((await getApplicationSupportDirectory()).path, name));

  Future<Object?> read() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return null;
      return jsonDecode(await file.readAsString());
    } catch (_) {
      return null;
    }
  }

  Future<void> write(Object? value) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(value));
    } catch (_) {}
  }
}
