import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/filter_switch.dart';
import '../models/saved_mix.dart';
import 'library_store.dart';

/// The Mix tab's six faders. Kept outside the tab so Siri, "Ask for a mix"
/// and saved mixes can set them too.
class MixState extends ChangeNotifier {
  static const faderCount = 6;

  final List<FilterSwitch> switches = List.generate(faderCount, (_) => FilterSwitch());
  StreamSubscription<String>? _tagDeleted;

  /// The faders before the last [apply], for Undo.
  List<Fader>? _beforeApply;

  /// Name of the saved mix the faders were last loaded from, if unchanged.
  String? _loadedName;

  MixState({LibraryStore? library}) {
    // A tag deleted in Settings → Pinned tags frees its fader.
    _tagDeleted = library?.tagDeleted.listen((tag) {
      var changed = false;
      for (final s in switches.where((s) => s.tag == tag)) {
        s.tag = null;
        s.position = SwitchPosition.neutral;
        changed = true;
      }
      if (changed) _changed();
    });
  }

  bool get isEmpty => switches.every((s) => s.tag == null);
  int get freeCount => switches.where((s) => s.tag == null).length;
  bool get canUndo => _beforeApply != null;
  String? get loadedName => _loadedName;

  List<Fader> get faders => [
    for (final s in switches)
      if (s.tag != null) (tag: s.tag!, position: s.position),
  ];

  /// Patches [tag] into the first free fader, or frees its fader if it's
  /// already patched. Returns false when every fader is in use.
  bool toggleTag(String tag) {
    final assigned = switches.where((s) => s.tag == tag).firstOrNull;
    if (assigned != null) {
      assigned.tag = null;
      assigned.position = SwitchPosition.neutral;
      _changed();
      return true;
    }
    final free = switches.where((s) => s.tag == null).firstOrNull;
    if (free == null) return false;
    free.tag = tag;
    _changed();
    return true;
  }

  void setPosition(FilterSwitch sw, SwitchPosition position) {
    if (sw.position == position) return;
    sw.position = position;
    _changed();
  }

  /// Steps a fader any → only → never → any.
  void cycle(FilterSwitch sw) => setPosition(sw, switch (sw.position) {
    SwitchPosition.neutral => SwitchPosition.require,
    SwitchPosition.require => SwitchPosition.exclude,
    SwitchPosition.exclude => SwitchPosition.neutral,
  });

  void reset() {
    _set(const []);
    _beforeApply = null;
    _changed();
  }

  /// Sets the faders to [faders] (at most [faderCount]), remembering the
  /// old ones for [undo]. [name] marks them as a saved mix.
  void apply(List<Fader> faders, {String? name}) {
    _beforeApply = this.faders;
    _set(faders);
    _loadedName = name;
    notifyListeners();
  }

  void applyMix(SavedMix mix) => apply(mix.faders, name: mix.name);

  /// Faders from Only / Any / Never tag lists, Only first. Tags listed twice
  /// keep their first position; anything past [faderCount] is dropped.
  static List<Fader> fadersFrom({
    List<String> only = const [],
    List<String> any = const [],
    List<String> never = const [],
  }) {
    final seen = <String>{};
    return [
      for (final (tags, position) in [
        (only, SwitchPosition.require),
        (any, SwitchPosition.neutral),
        (never, SwitchPosition.exclude),
      ])
        for (final tag in tags)
          if (seen.add(tag)) (tag: tag, position: position),
    ].take(faderCount).toList();
  }

  void undo() {
    final before = _beforeApply;
    if (before == null) return;
    _set(before);
    _beforeApply = null;
    _loadedName = null;
    notifyListeners();
  }

  void _set(List<Fader> faders) {
    for (final (i, s) in switches.indexed) {
      final f = i < faders.length ? faders[i] : null;
      s.tag = f?.tag;
      s.position = f?.position ?? SwitchPosition.neutral;
    }
  }

  /// A hand edit: Undo and the saved-mix name no longer apply.
  void _changed() {
    _beforeApply = null;
    _loadedName = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _tagDeleted?.cancel();
    super.dispose();
  }
}
