import 'package:flutter/foundation.dart';

import '../models/saved_mix.dart';
import '../services/json_file.dart';

/// Mixes saved from the Mix tab, in the order they were saved. Kept in a
/// JSON file in the app support directory.
class SavedMixes extends ChangeNotifier {
  static const _file = JsonFile('saved_mixes.json');

  final List<SavedMix> _mixes = [];

  List<SavedMix> get mixes => List.unmodifiable(_mixes);

  SavedMix? byId(String id) => _mixes.where((m) => m.id == id).firstOrNull;

  /// The mix called [name], ignoring case and spaces, as Siri hears it.
  SavedMix? byName(String name) =>
      _mixes.where((m) => _norm(m.name) == _norm(name)).firstOrNull;

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  Future<void> load() async {
    final json = await _file.read();
    if (json is! List) return;
    _mixes
      ..clear()
      ..addAll(json.map(SavedMix.fromJson).whereType<SavedMix>());
    notifyListeners();
  }

  /// Saves [faders] as [name]. A mix with the same name is replaced.
  SavedMix save(String name, List<Fader> faders) {
    final existing = byName(name);
    final mix = SavedMix(
      id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      name: name.trim(),
      faders: faders,
    );
    final i = existing == null ? -1 : _mixes.indexOf(existing);
    i == -1 ? _mixes.add(mix) : _mixes[i] = mix;
    _changed();
    return mix;
  }

  /// False when another mix already has [name]: Siri goes by the name.
  bool rename(SavedMix mix, String name) {
    final i = _mixes.indexWhere((m) => m.id == mix.id);
    if (i == -1 || name.trim().isEmpty) return true;
    if (_mixes.any((m) => m.id != mix.id && _norm(m.name) == _norm(name))) return false;
    _mixes[i] = mix.rename(name.trim());
    _changed();
    return true;
  }

  void delete(SavedMix mix) {
    _mixes.removeWhere((m) => m.id == mix.id);
    _changed();
  }

  void _changed() {
    notifyListeners();
    _file.write([for (final m in _mixes) m.toJson()]);
  }
}
