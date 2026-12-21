import 'filter_switch.dart';

/// One patched fader: a tag and where its switch sits.
typedef Fader = ({String tag, SwitchPosition position});

/// A mix kept under a name, so it can be played again (or by Siri). It keeps
/// its faders rather than a song list, so songs tagged later join it.
class SavedMix {
  final String id;
  final String name;
  final List<Fader> faders;

  const SavedMix({required this.id, required this.name, required this.faders});

  SavedMix rename(String name) => SavedMix(id: id, name: name, faders: faders);

  List<FilterSwitch> toSwitches() => [
    for (final f in faders) FilterSwitch(tag: f.tag, position: f.position),
  ];

  List<String> tagsAt(SwitchPosition position) =>
      [for (final f in faders) if (f.position == position) f.tag];

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'faders': [for (final f in faders) {'tag': f.tag, 'position': f.position.name}],
  };

  static SavedMix? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], name = json['name'], faders = json['faders'];
    if (id is! String || name is! String || faders is! List) return null;
    return SavedMix(
      id: id,
      name: name,
      faders: [
        for (final f in faders.whereType<Map>())
          if (f['tag'] is String)
            (
              tag: f['tag'] as String,
              position: SwitchPosition.values.firstWhere(
                (p) => p.name == f['position'],
                orElse: () => SwitchPosition.neutral,
              ),
            ),
      ],
    );
  }
}
