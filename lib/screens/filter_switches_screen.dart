import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../layout/screen_layout.dart';
import '../models/filter_switch.dart';
import '../models/song.dart';
import '../state/filtering.dart';
import '../state/library_store.dart';
import '../state/queue_player.dart';
import '../theme/organic.dart';
import '../widgets/now_playing_bar.dart';

const _switchCount = 6;

/// The Mix tab: the six filter switches as a switchboard of three-position
/// faders (ONLY / ANY / NO), the active filters read back as a sentence, and
/// the matching songs.
class FilterSwitchesScreen extends StatefulWidget {
  const FilterSwitchesScreen({super.key});

  @override
  State<FilterSwitchesScreen> createState() => _FilterSwitchesScreenState();
}

class _FilterSwitchesScreenState extends State<FilterSwitchesScreen> {
  final List<FilterSwitch> _switches = List.generate(_switchCount, (_) => FilterSwitch());
  bool _resultsExpanded = false;
  StreamSubscription<String>? _tagDeleted;

  /// The results last handed to the player, so it only hears about changes.
  List<String> _sentMatches = [];

  @override
  void initState() {
    super.initState();
    // A tag deleted in Settings → Pinned tags frees its fader.
    _tagDeleted = context.read<LibraryStore>().tagDeleted.listen((tag) {
      final sw = _switches.where((s) => s.tag == tag).toList();
      if (sw.isEmpty || !mounted) return;
      setState(() {
        for (final s in sw) {
          s.tag = null;
          s.position = SwitchPosition.neutral;
        }
      });
    });
  }

  @override
  void dispose() {
    _tagDeleted?.cancel();
    super.dispose();
  }

  /// Patches [tag] into the first free fader, or frees its fader if it's
  /// already patched.
  void _toggleTag(String tag) {
    final assignedIndex = _switches.indexWhere((s) => s.tag == tag);
    if (assignedIndex != -1) {
      setState(() {
        _switches[assignedIndex].tag = null;
        _switches[assignedIndex].position = SwitchPosition.neutral;
      });
      return;
    }
    final emptyIndex = _switches.indexWhere((s) => s.tag == null);
    if (emptyIndex == -1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All 6 faders are in use. Long-press one to free it.')),
      );
      return;
    }
    setState(() => _switches[emptyIndex].tag = tag);
  }

  /// Frees every fader, back to an empty switchboard.
  void _reset() => setState(() {
    for (final sw in _switches) {
      sw.tag = null;
      sw.position = SwitchPosition.neutral;
    }
  });

  void _setPosition(FilterSwitch sw, SwitchPosition position) =>
      setState(() => sw.position = position);

  /// Tapping a tag in the sentence steps it any → only → never → any.
  void _cycle(FilterSwitch sw) {
    _setPosition(sw, switch (sw.position) {
      SwitchPosition.neutral => SwitchPosition.require,
      SwitchPosition.require => SwitchPosition.exclude,
      SwitchPosition.exclude => SwitchPosition.neutral,
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final libraryStore = context.watch<LibraryStore>();
    final queuePlayer = context.watch<QueuePlayer>();
    final matches = applyFilters(libraryStore.songs, _switches);
    // A playing Mix queue follows the results: fader moves, Reset, tags
    // edited on other tabs. The player ignores this for Library queues.
    final paths = [for (final s in matches) s.filePath];
    if (!listEquals(paths, _sentMatches)) {
      _sentMatches = paths;
      queuePlayer.updateMixQueue(matches);
    }
    final allTags = libraryStore.allTags.toList()..sort();
    final unassigned = allTags.where((t) => !_switches.any((s) => s.tag == t)).toList();
    final slotsLeft = _switches.where((s) => s.tag == null).length;

    final bottomPadding = queuePlayer.currentSong == null ? 24.0 : NowPlayingBar.dockClearance + 12;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 14, 0),
      child: Row(
        children: [
          Expanded(child: Text('Mix', style: Organic.headingStyle(30))),
          TextButton.icon(
            onPressed: slotsLeft == _switchCount ? null : _reset,
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: const Text('Reset'),
          ),
        ],
      ),
    );
    final faders = Container(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(32)),
      child: Row(
        children: [
          for (final sw in _switches)
            Expanded(
              child: _Fader(
                sw: sw,
                onChanged: (position) => _setPosition(sw, position),
                onClear: () => _toggleTag(sw.tag!),
              ),
            ),
        ],
      ),
    );
    final sentence = Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
      child: _MixSentence(switches: _switches, onCycle: _cycle),
    );
    final results = _ResultsCard(
      matches: matches,
      queuePlayer: queuePlayer,
      expanded: _resultsExpanded,
      onToggle: () => setState(() => _resultsExpanded = !_resultsExpanded),
    );
    final hint = Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
      child: Text(
        allTags.isEmpty
            ? 'No tags yet. Tag some songs in the Tag tab first.'
            : 'Patch a tag into a free fader · $slotsLeft of $_switchCount free'
                  '${slotsLeft < _switchCount ? ' · long-press a fader to free it' : ''}',
        style: TextStyle(fontSize: 12, color: c.neutral700),
      ),
    );
    final tagChips = Padding(
      padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final tag in unassigned)
            Material(
              color: Colors.transparent,
              shape: StadiumBorder(side: BorderSide(color: c.accent)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _toggleTag(tag),
                hoverColor: c.accent100,
                child: Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      '+ $tag',
                      style: TextStyle(fontSize: 12, letterSpacing: 0.24, color: c.accent),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Landscape and wide panes: the faders and the tags to patch on
          // the left, the sentence and the results beside them.
          if (isLandscapeBox(constraints) || constraints.maxWidth >= 900) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [header, faders, hint, tagChips],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.only(top: 44, bottom: bottomPadding),
                    children: [sentence, results],
                  ),
                ),
              ],
            );
          }
          return ListView(
            padding: EdgeInsets.only(bottom: bottomPadding),
            children: [header, faders, sentence, results, hint, tagChips],
          );
        },
      ),
    );
  }
}

/// One vertical three-position fader. Tap the top, middle or bottom third
/// (or drag the knob) to pick ONLY / ANY / NO. Empty faders are dimmed and
/// inert; long-press a patched one to free it.
class _Fader extends StatelessWidget {
  final FilterSwitch sw;
  final ValueChanged<SwitchPosition> onChanged;
  final VoidCallback onClear;

  const _Fader({required this.sw, required this.onChanged, required this.onClear});

  static const _trackHeight = 120.0;
  static const _knobSize = 36.0;

  static SwitchPosition _positionAt(double dy) {
    if (dy < _trackHeight / 3) return SwitchPosition.require;
    if (dy < _trackHeight * 2 / 3) return SwitchPosition.neutral;
    return SwitchPosition.exclude;
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final tag = sw.tag;
    final hasTag = tag != null;
    final (knobTop, knobColor, knobText, spoken) = switch (sw.position) {
      _ when !hasTag => (42.0, c.neutral300, '', 'empty'),
      SwitchPosition.require => (3.0, c.accent2_600, 'ONLY', 'only'),
      SwitchPosition.neutral => (42.0, c.neutral500, 'ANY', 'any'),
      SwitchPosition.exclude => (81.0, c.accent, 'NO', 'never'),
    };

    return Semantics(
      label: hasTag ? 'Fader for $tag: $spoken' : 'Empty fader',
      child: Opacity(
        opacity: hasTag ? 1 : 0.4,
        child: IgnorePointer(
          ignoring: !hasTag,
          child: Column(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => onChanged(_positionAt(d.localPosition.dy)),
                onVerticalDragUpdate: (d) {
                  final next = _positionAt(d.localPosition.dy);
                  if (next != sw.position) onChanged(next);
                },
                onLongPress: hasTag ? onClear : null,
                child: Container(
                  width: 42,
                  height: _trackHeight,
                  decoration: BoxDecoration(
                    color: c.neutral200,
                    borderRadius: BorderRadius.circular(999),
                    // Approximates the mock's inset shadow with a darker rim.
                    border: Border.all(color: c.divider.withValues(alpha: 0.08)),
                  ),
                  child: Stack(
                    children: [
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.ease,
                        left: 2,
                        top: knobTop - 1,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: _knobSize,
                          height: _knobSize,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: knobColor,
                            shape: BoxShape.circle,
                            boxShadow: c.shadowMd,
                          ),
                          child: Text(
                            knobText,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: c.neutral100,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tag ?? 'empty',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, height: 1.15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Play songs tagged [chill] and any of [rap] [pop] but never [explicit]."
/// Each tag is a chip that cycles its fader when tapped.
class _MixSentence extends StatelessWidget {
  final List<FilterSwitch> switches;
  final ValueChanged<FilterSwitch> onCycle;

  const _MixSentence({required this.switches, required this.onCycle});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final required = switches.where((s) => s.tag != null && s.position == SwitchPosition.require);
    final anyOf = switches.where((s) => s.tag != null && s.position == SwitchPosition.neutral);
    final excluded = switches.where((s) => s.tag != null && s.position == SwitchPosition.exclude);
    final style = Organic.headingStyle(21, height: 1.65);
    final muted = TextStyle(color: c.neutral500);

    InlineSpan chip(FilterSwitch sw) {
      final excluded = sw.position == SwitchPosition.exclude;
      return WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Material(
            color: switch (sw.position) {
              SwitchPosition.require => c.accent2_600,
              SwitchPosition.neutral => c.neutral500,
              SwitchPosition.exclude => c.accent,
            },
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onCycle(sw),
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    sw.tag!,
                    style: Organic.headingStyle(17, color: c.neutral100, height: 1).copyWith(
                      decoration: excluded ? TextDecoration.lineThrough : null,
                      decorationColor: c.neutral100,
                      decorationThickness: 2,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final hasIncludes = required.isNotEmpty || anyOf.isNotEmpty;

    return Text.rich(
      TextSpan(
        style: style,
        children: [
          if (!hasIncludes) ...[
            const TextSpan(text: 'Play '),
            TextSpan(text: 'every song', style: muted),
            if (excluded.isNotEmpty) const TextSpan(text: ' except ones tagged '),
          ] else ...[
            const TextSpan(text: 'Play songs tagged '),
            for (final sw in required) chip(sw),
            if (anyOf.isNotEmpty) TextSpan(text: required.isEmpty ? 'any of ' : ' and any of '),
            for (final sw in anyOf) chip(sw),
            if (excluded.isNotEmpty) const TextSpan(text: ' but never '),
          ],
          for (final sw in excluded) chip(sw),
          const TextSpan(text: '.'),
        ],
      ),
    );
  }
}

class _ResultsCard extends StatelessWidget {
  final List<Song> matches;
  final QueuePlayer queuePlayer;
  final bool expanded;
  final VoidCallback onToggle;

  const _ResultsCard({
    required this.matches,
    required this.queuePlayer,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 16, 14, 0),
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(30)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Builder(
            builder: (context) {
              final toggle = GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onToggle,
                child: Row(
                  children: [
                    Text(
                      '${matches.length}',
                      style: Organic.headingStyle(30, height: 1, color: c.accent700),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '${matches.length == 1 ? 'song' : 'songs'} match',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: const Icon(Icons.expand_more_rounded, size: 22),
                    ),
                  ],
                ),
              );
              final playAll = FilledButton(
                onPressed: matches.isEmpty
                    ? null
                    : () => queuePlayer.setQueue(matches, source: QueueSource.mix),
                child: const Text('Play all'),
              );
              // At the largest text sizes the button goes under the count
              // instead of squeezing it.
              if (MediaQuery.textScalerOf(context).scale(14) > 24) {
                return Padding(
                  padding: const EdgeInsets.only(right: 10, bottom: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [toggle, const SizedBox(height: 6), playAll],
                  ),
                );
              }
              return ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Row(
                  children: [
                    Expanded(child: toggle),
                    playAll,
                  ],
                ),
              );
            },
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 4, 10, 8),
              child: matches.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'No songs match this combination.',
                        style: TextStyle(fontSize: 13, color: c.neutral700),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < matches.length; i++) _matchRow(c, matches[i], i),
                      ],
                    ),
            ),
        ],
      ),
    );
  }

  Widget _matchRow(OrganicColors c, Song song, int index) {
    final isCurrent = queuePlayer.currentSong?.filePath == song.filePath;
    return InkWell(
      onTap: () {
        if (isCurrent) {
          queuePlayer.togglePlayPause();
        } else {
          queuePlayer.setQueue(matches, startIndex: index, source: QueueSource.mix);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.divider)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              song.title,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: isCurrent ? c.accent700 : c.text,
              ),
            ),
            if (song.tags.isNotEmpty)
              Text(song.tags.join(', '), style: TextStyle(fontSize: 12, color: c.neutral700)),
          ],
        ),
      ),
    );
  }
}
