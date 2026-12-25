import 'package:flutter/material.dart';

import '../services/json_file.dart';

/// Whether the app follows the system's light/dark setting or is pinned to
/// one. Kept in a JSON file in the app support directory, like the Tag pad
/// settings.
class ThemeSettings extends ChangeNotifier {
  static const _file = JsonFile('theme.json');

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

  Future<void> load() async {
    final json = await _file.read();
    if (json is! Map) return;
    _mode = ThemeMode.values.asNameMap()[json['mode']] ?? ThemeMode.system;
    _discFromArt = json['discFromArt'] != false;
    _strongContrast = json['strongContrast'] == true;
    notifyListeners();
  }

  void _save() => _file.write({
    'mode': _mode.name,
    'discFromArt': _discFromArt,
    'strongContrast': _strongContrast,
  });
}
