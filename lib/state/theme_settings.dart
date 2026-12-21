import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Whether the app follows the system's light/dark setting or is pinned to
/// one. Kept in a JSON file in the app support directory, like the Tag pad
/// settings.
class ThemeSettings extends ChangeNotifier {
  ThemeMode _mode = ThemeMode.system;
  bool _discFromArt = true;
  bool _strongContrast = false;

  ThemeMode get mode => _mode;

  /// Whether the stronger-contrast palette is always on. It also comes on
  /// by itself whenever the system's Increase Contrast is on.
  bool get strongContrast => _strongContrast;

  void setStrongContrast(bool value) {
    if (_strongContrast == value) return;
    _strongContrast = value;
    notifyListeners();
    _save();
  }

  /// Whether the Player's disc takes its colours from the song's cover art
  /// (when it has any) instead of the theme's sage and clay.
  bool get discFromArt => _discFromArt;

  void setDiscFromArt(bool value) {
    if (_discFromArt == value) return;
    _discFromArt = value;
    notifyListeners();
    _save();
  }

  void setMode(ThemeMode mode) {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    _save();
  }

  static Future<File> _file() async =>
      File(p.join((await getApplicationSupportDirectory()).path, 'theme.json'));

  Future<void> load() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return;
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      _mode = ThemeMode.values.asNameMap()[json['mode']] ?? ThemeMode.system;
      _discFromArt = json['discFromArt'] as bool? ?? true;
      _strongContrast = json['strongContrast'] as bool? ?? false;
      notifyListeners();
    } catch (_) {
      // A corrupt file just means following the system.
    }
  }

  Future<void> _save() async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'mode': _mode.name,
          'discFromArt': _discFromArt,
          'strongContrast': _strongContrast,
        }),
      );
    } catch (_) {}
  }
}
