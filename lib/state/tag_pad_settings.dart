import 'package:flutter/foundation.dart';

import '../services/json_file.dart';

enum TagSort { alphabetical, mostUsed }

/// How the Tag pad orders tags: up to [maxPinned] pinned tags first in the
/// user's order, then the rest by [sort]. Kept in a JSON file in the app
/// support directory, like the desktop folder list.
class TagPadSettings extends ChangeNotifier {
  static const maxPinned = 12;
  static const _file = JsonFile('tag_pad.json');

  final List<String> _pinned = [];
  TagSort _sort = TagSort.alphabetical;

  List<String> get pinned => List.unmodifiable(_pinned);
  TagSort get sort => _sort;
  bool get isFull => _pinned.length >= maxPinned;

  /// Pinned tags still in [allTags] in their pinned order, then the rest
  /// sorted by [sort]. [songCount] gives how many songs have a tag.
  ({List<String> pinned, List<String> rest}) arrange(
    Set<String> allTags,
    int Function(String tag) songCount,
  ) {
    final pinned = _pinned.where(allTags.contains).toList();
    final rest = allTags.where((t) => !_pinned.contains(t)).toList()..sort();
    if (_sort == TagSort.mostUsed) {
      // Ties fall back to A–Z.
      rest.sort((a, b) {
        final byCount = songCount(b).compareTo(songCount(a));
        return byCount != 0 ? byCount : a.compareTo(b);
      });
    }
    return (pinned: pinned, rest: rest);
  }

  void pin(String tag) {
    if (isFull || _pinned.contains(tag)) return;
    _pinned.add(tag);
    _changed();
  }

  void unpin(String tag) {
    if (_pinned.remove(tag)) _changed();
  }

  void move(int from, int to) {
    if (from == to) return;
    _pinned.insert(to, _pinned.removeAt(from));
    _changed();
  }

  void setSort(TagSort sort) {
    if (_sort == sort) return;
    _sort = sort;
    _changed();
  }

  void _changed() {
    notifyListeners();
    _save();
  }

  Future<void> load() async {
    final json = await _file.read();
    if (json is! Map) return;
    final pinned = json['pinned'];
    _pinned
      ..clear()
      ..addAll([if (pinned is List) ...pinned.whereType<String>().take(maxPinned)]);
    _sort = json['sort'] == 'mostUsed' ? TagSort.mostUsed : TagSort.alphabetical;
    notifyListeners();
  }

  void _save() => _file.write({'pinned': _pinned, 'sort': _sort.name});
}
