import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../layout/screen_layout.dart';
import '../models/filter_switch.dart';
import '../models/song.dart';
import '../state/filtering.dart';
import '../state/library_store.dart';
import '../state/mix_state.dart';
import '../state/queue_player.dart';
import '../state/saved_mixes.dart';
import '../state/tag_pad_settings.dart';
import '../theme/organic.dart';
import '../widgets/accessibility.dart';
import '../widgets/ask_for_mix.dart';
import '../widgets/now_playing_bar.dart';
import '../widgets/save_mix_sheet.dart';

const _switchCount = MixState.faderCount;

/// How a position is said aloud, and in the sentence.
String _spoken(SwitchPosition p) => switch (p) {
  SwitchPosition.require => 'Only',
  SwitchPosition.neutral => 'Any',
  SwitchPosition.exclude => 'Never',
};

/// One step up the fader (toward ONLY), or null at the top.
SwitchPosition? _above(SwitchPosition p) => switch (p) {
  SwitchPosition.exclude => SwitchPosition.neutral,
  SwitchPosition.neutral => SwitchPosition.require,
  SwitchPosition.require => null,
};

/// One step down the fader (toward NO), or null at the bottom.
SwitchPosition? _below(SwitchPosition p) => switch (p) {
  SwitchPosition.require => SwitchPosition.neutral,
  SwitchPosition.neutral => SwitchPosition.exclude,
  SwitchPosition.exclude => null,
};

/// What a tap does: any → only → never → any, the same as tapping the tag
/// in the sentence.
SwitchPosition _nextInCycle(SwitchPosition p) => switch (p) {
  SwitchPosition.neutral => SwitchPosition.require,
  SwitchPosition.require => SwitchPosition.exclude,
  SwitchPosition.exclude => SwitchPosition.neutral,
};

String _matchCount(int n) => n == 1 ? '1 song matches' : '$n songs match';

/// The Mix tab: the six filter switches as a switchboard of three-position
/// faders (ONLY / ANY / NO), the active filters read back as a sentence, and
/// the matching songs. The faders live in [MixState], so Siri, "Ask for a
/// mix" and saved mixes can set them too.
class FilterSwitchesScreen extends StatefulWidget {
  const FilterSwitchesScreen({super.key});

  @override
  State<FilterSwitchesScreen> createState() => _FilterSwitchesScreenState();
}

class _FilterSwitchesScreenState extends State<FilterSwitchesScreen> {
  bool _resultsExpanded = false;

  /// The results last handed to the player, so it only hears about changes.
  List<String> _sentMatches = [];

  /// Patches [tag] into the first free fader, or frees its fader if it's
  /// already patched.
  void _toggleTag(MixState mix, String tag) {
    final assigned = mix.switches.indexWhere((s) => s.tag == tag);
    if (!mix.toggleTag(tag)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All 6 faders are in use. Long-press one to free it.')),
      );
      return;
    }
    if (assigned != -1) {
      announce(context, '$tag removed from the mix.');
    } else {
      final at = mix.switches.indexWhere((s) => s.tag == tag);
      announce(context, '$tag is on fader ${at + 1}, set to any.');
    }
  }

  void _setPosition(MixState mix, FilterSwitch sw, SwitchPosition position) {
    if (sw.position == position) return;
    // A tick for every position the knob lands on, by finger, keyboard or
    // VoiceOver.
    HapticFeedback.selectionClick();
    mix.setPosition(sw, position);
  }

  Future<void> _save(MixState mix) async {
    final savedMixes = context.read<SavedMixes>();
    final name = await showSaveMixSheet(context, suggested: mix.loadedName ?? _suggestName(mix));
    if (name == null || !mounted) return;
    savedMixes.save(name, mix.faders);
    ScaffoldMessenger.of(context)
        .showSnackBar(
          SnackBar(
            content: Text('Saved “$name”.${Platform.isIOS ? ' Siri can play it too.' : ''}'),
          ),
        );
  }

  /// "Road trip": the first Only (or Any) tag, capitalised.
  static String _suggestName(MixState mix) {
    final faders = mix.faders;
    final first =
        faders.where((f) => f.position == SwitchPosition.require).firstOrNull ??
        faders.where((f) => f.position == SwitchPosition.neutral).firstOrNull;
    final tag = first?.tag ?? '';
    return tag.isEmpty ? '' : tag[0].toUpperCase() + tag.substring(1);
  }

  /// What VoiceOver says for [sw] at [position]: the position, then how
  /// many songs the mix would match with it there.
  String _describe(
    List<Song> songs,
    List<FilterSwitch> switches,
    FilterSwitch sw,
    SwitchPosition position,
  ) {
    final count = position == sw.position
        ? applyFilters(songs, switches).length
        : applyFilters(songs, [
            for (final s in switches)
              identical(s, sw) ? FilterSwitch(tag: s.tag, position: position) : s,
          ]).length;
    return '${_spoken(position)}. ${_matchCount(count)}';
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final libraryStore = context.watch<LibraryStore>();
    final queuePlayer = context.watch<QueuePlayer>();
    final mix = context.watch<MixState>();
    final switches = mix.switches;
    final matches = applyFilters(libraryStore.songs, switches);
    // A playing Mix queue follows the results: fader moves, Reset, tags
    // edited on other tabs. The player ignores this for Library queues.
    final paths = [for (final s in matches) s.filePath];
    if (!listEquals(paths, _sentMatches)) {
      _sentMatches = paths;
      queuePlayer.updateMixQueue(matches);
    }
    final allTags = libraryStore.allTags.toList()..sort();
    final unassigned = allTags.where((t) => !switches.any((s) => s.tag == t)).toList();
    // Pinned tags (Settings › Pinned tags) get big buttons, the rest chips.
    final pinned = context.watch<TagPadSettings>().pinned.where(unassigned.contains).toList();
    final spare = unassigned.where((t) => !pinned.contains(t)).toList();
    final slotsLeft = mix.freeCount;

    final bottomPadding = queuePlayer.currentSong == null
        ? 24.0
        : NowPlayingBar.clearanceOf(context) + 12;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 14, 0),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              container: true,
              header: true,
              child: Text('Mix', style: Organic.headingStyle(30)),
            ),
          ),
          Semantics(
            container: true,
            button: true,
            enabled: !mix.isEmpty,
            label: 'Reset',
            hint: 'Frees all six faders',
            onTap: mix.isEmpty ? null : mix.reset,
            excludeSemantics: true,
            child: TextButton.icon(
              onPressed: mix.isEmpty ? null : mix.reset,
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('Reset'),
            ),
          ),
        ],
      ),
    );
    // From 135% text up, two rows of three, so tag names have room.
    final bigText = MediaQuery.textScalerOf(context).scale(11) / 11 >= 1.35;
    Widget fader(int i) {
      final sw = switches[i];
      return Expanded(
        child: _Fader(
          key: ValueKey('fader-$i'),
          sw: sw,
          number: i + 1,
          labelLines: bigText ? 2 : 1,
          describe: (position) => _describe(libraryStore.songs, switches, sw, position),
          onChanged: (position) => _setPosition(mix, sw, position),
          onClear: () => _toggleTag(mix, sw.tag!),
        ),
      );
    }

    final faders = Container(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(32)),
      child: bigText
          ? Column(
              children: [
                Row(children: [for (var i = 0; i < 3; i++) fader(i)]),
                const SizedBox(height: 14),
                Row(children: [for (var i = 3; i < _switchCount; i++) fader(i)]),
              ],
            )
          : Row(children: [for (var i = 0; i < _switchCount; i++) fader(i)]),
    );
    final sentence = Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
      child: _MixSentence(
        switches: switches,
        onCycle: (sw) => _setPosition(mix, sw, _nextInCycle(sw.position)),
      ),
    );
    final results = _ResultsCard(
      matches: matches,
      queuePlayer: queuePlayer,
      expanded: _resultsExpanded,
      onToggle: () => setState(() => _resultsExpanded = !_resultsExpanded),
      onSave: mix.isEmpty ? null : () => _save(mix),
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
    // Pinned tags as big buttons. To VoiceOver they're the same as the
    // chips: "chill, button, puts this tag on a free fader". They grow with
    // the text instead of clipping the name.
    final pinnedHeight = 48 * (MediaQuery.textScalerOf(context).scale(17) / 17).clamp(1.0, 2.2);
    Widget pinnedButton(String tag) => Semantics(
      container: true,
      button: true,
      label: tag,
      hint: 'Puts this tag on a free fader',
      onTap: () => _toggleTag(mix, tag),
      excludeSemantics: true,
      child: SizedBox(
        height: pinnedHeight,
        child: Material(
          color: c.surface,
          shape: StadiumBorder(side: BorderSide(color: c.accent, width: 1.5)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _toggleTag(mix, tag),
            hoverColor: c.accent100,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '+ $tag',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Organic.headingStyle(17, color: c.accent700),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final pinnedColumns = bigText ? 2 : 3;
    final pinnedButtons = Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Column(
        children: [
          for (var i = 0; i < pinned.length; i += pinnedColumns)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
              child: Row(
                children: [
                  for (var j = i; j < i + pinnedColumns; j++) ...[
                    if (j > i) const SizedBox(width: 8),
                    Expanded(child: j < pinned.length ? pinnedButton(pinned[j]) : const SizedBox()),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
    final askForMix = AskForMix(tags: allTags);
    final tagChips = Padding(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final tag in spare)
            Semantics(
              container: true,
              button: true,
              label: tag,
              hint: 'Puts this tag on a free fader',
              onTap: () => _toggleTag(mix, tag),
              excludeSemantics: true,
              child: Material(
                color: Colors.transparent,
                shape: StadiumBorder(side: BorderSide(color: c.accent)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _toggleTag(mix, tag),
                  hoverColor: c.accent100,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        '+ $tag',
                        style: TextStyle(fontSize: 12, letterSpacing: 0.24, color: c.accent700),
                      ),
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
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      header,
                      askForMix,
                      faders,
                      hint,
                      if (pinned.isNotEmpty) pinnedButtons,
                      tagChips,
                    ],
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
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.only(bottom: bottomPadding),
            children: [
              header,
              askForMix,
              faders,
              sentence,
              results,
              hint,
              if (pinned.isNotEmpty) pinnedButtons,
              tagChips,
            ],
          );
        },
      ),
    );
  }
}

/// One vertical three-position fader. Tap the top, middle or bottom third
/// of its column (or drag the knob) to pick ONLY / ANY / NO. Empty faders
/// are dimmed and inert; long-press a patched one to free it.
///
/// To VoiceOver and TalkBack it's one adjustable item, like a slider: the
/// tag is its name, "Only. 8 songs match" its value; swipe up or down to
/// move it, double-tap to step through the positions, and the Actions
/// rotor sets a position directly or frees the fader. From a keyboard: ↑ /
/// ↓, Enter or Space, and Delete. See ACCESSIBILITY.md, section 1.
class _Fader extends StatelessWidget {
  final FilterSwitch sw;

  /// 1 to 6, left to right.
  final int number;
  final int labelLines;

  /// The spoken value for a position, e.g. "Only. 8 songs match".
  final String Function(SwitchPosition) describe;
  final ValueChanged<SwitchPosition> onChanged;
  final VoidCallback onClear;

  const _Fader({
    super.key,
    required this.sw,
    required this.number,
    required this.labelLines,
    required this.describe,
    required this.onChanged,
    required this.onClear,
  });

  static const _trackHeight = 120.0;
  static const _knobSize = 36.0;

  static const setOnly = CustomSemanticsAction(label: 'Set to only');
  static const setAny = CustomSemanticsAction(label: 'Set to any');
  static const setNever = CustomSemanticsAction(label: 'Set to never');
  static const remove = CustomSemanticsAction(label: 'Remove from the mix');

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
    final (knobTop, knobColor, knobText) = switch (sw.position) {
      _ when !hasTag => (42.0, c.neutral300, ''),
      SwitchPosition.require => (3.0, c.accent2_600, 'ONLY'),
      SwitchPosition.neutral => (42.0, c.neutral500, 'ANY'),
      SwitchPosition.exclude => (81.0, c.accent, 'NO'),
    };
    final up = _above(sw.position);
    final down = _below(sw.position);
    void moveUp() => onChanged(up!);
    void moveDown() => onChanged(down!);
    void step() => onChanged(_nextInCycle(sw.position));

    final track = Container(
      width: 42,
      height: _trackHeight,
      decoration: BoxDecoration(
        color: c.neutral200,
        borderRadius: BorderRadius.circular(999),
        // Approximates the mock's inset shadow with a darker rim; a real
        // outline with Increase Contrast.
        border: c.controlOutline ?? Border.all(color: c.divider.withValues(alpha: 0.08)),
      ),
      child: Stack(
        children: [
          AnimatedPositioned(
            duration: motion(context, const Duration(milliseconds: 180)),
            curve: Curves.ease,
            left: c.strong ? 1.5 : 2,
            top: knobTop - (c.strong ? 1.5 : 1),
            child: AnimatedContainer(
              duration: motion(context, const Duration(milliseconds: 180)),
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
                // The word on the knob only repeats what its position
                // shows, so it stops growing before it would spill out.
                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: c.neutral100),
              ),
            ),
          ),
        ],
      ),
    );

    final fader = Column(
      children: [
        KeyboardFocus(
          enabled: hasTag,
          onActivate: step,
          borderRadius: BorderRadius.circular(22),
          keys: {
            if (up != null) const SingleActivator(LogicalKeyboardKey.arrowUp): moveUp,
            if (down != null) const SingleActivator(LogicalKeyboardKey.arrowDown): moveDown,
            const SingleActivator(LogicalKeyboardKey.delete): onClear,
            const SingleActivator(LogicalKeyboardKey.backspace): onClear,
          },
          child: GestureDetector(
            // The Semantics below describes the fader; its gestures would
            // only add a tap that always lands mid-track.
            excludeFromSemantics: true,
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => onChanged(_positionAt(d.localPosition.dy)),
            onVerticalDragUpdate: (d) {
              final next = _positionAt(d.localPosition.dy);
              if (next != sw.position) onChanged(next);
            },
            onLongPress: hasTag ? onClear : null,
            // The whole width of the column is the touch target, not just
            // the 42 pt track.
            child: SizedBox(
              width: double.infinity,
              child: Center(child: track),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tag ?? 'empty',
          maxLines: labelLines,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, height: 1.15),
        ),
      ],
    );

    return Semantics(
      container: true,
      slider: hasTag,
      enabled: hasTag,
      label: hasTag ? tag : 'Empty fader $number',
      value: hasTag ? describe(sw.position) : null,
      increasedValue: hasTag && up != null ? describe(up) : null,
      decreasedValue: hasTag && down != null ? describe(down) : null,
      hint: hasTag
          ? 'Double-tap to step through only, any and never.'
          : 'Add a tag from the list below.',
      onIncrease: hasTag && up != null ? moveUp : null,
      onDecrease: hasTag && down != null ? moveDown : null,
      onTap: hasTag ? step : null,
      onLongPress: hasTag ? onClear : null,
      customSemanticsActions: hasTag
          ? {
              setOnly: () => onChanged(SwitchPosition.require),
              setAny: () => onChanged(SwitchPosition.neutral),
              setNever: () => onChanged(SwitchPosition.exclude),
              remove: onClear,
            }
          : null,
      excludeSemantics: true,
      child: Opacity(
        opacity: hasTag ? 1 : 0.4,
        child: IgnorePointer(ignoring: !hasTag, child: fader),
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
    final muted = TextStyle(color: c.neutral700);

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

    // Read as one line. The chips in it aren't separate stops: the faders
    // above do the same job and are easier to use with VoiceOver.
    List<String> tags(Iterable<FilterSwitch> s) => [for (final sw in s) sw.tag!];
    final spoken = StringBuffer();
    if (!hasIncludes) {
      spoken.write('Play every song');
      if (excluded.isNotEmpty) {
        spoken.write(' except ones tagged ${spokenList(tags(excluded), and: 'or')}');
      }
    } else {
      spoken.write('Play songs tagged');
      if (required.isNotEmpty) spoken.write(' ${spokenList(tags(required))}');
      if (anyOf.isNotEmpty) {
        spoken.write(
          '${required.isEmpty ? '' : ' and'} any of ${spokenList(tags(anyOf), and: 'or')}',
        );
      }
      if (excluded.isNotEmpty) {
        spoken.write(' but never ${spokenList(tags(excluded), and: 'or')}');
      }
    }
    spoken.write('.');

    final sentence = Text.rich(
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
    return Semantics(
      container: true,
      label: spoken.toString(),
      excludeSemantics: true,
      child: sentence,
    );
  }
}

class _ResultsCard extends StatelessWidget {
  final List<Song> matches;
  final QueuePlayer queuePlayer;
  final bool expanded;
  final VoidCallback onToggle;

  /// Null while the faders are empty: there's nothing to save.
  final VoidCallback? onSave;

  const _ResultsCard({
    required this.matches,
    required this.queuePlayer,
    required this.expanded,
    required this.onToggle,
    required this.onSave,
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
          LayoutBuilder(
            builder: (context, constraints) {
              final toggle = Semantics(
                container: true,
                button: true,
                expanded: expanded,
                label: _matchCount(matches.length),
                hint: expanded ? 'Hides the songs' : 'Shows the songs',
                onTap: onToggle,
                excludeSemantics: true,
                child: KeyboardFocus(
                  onActivate: onToggle,
                  child: GestureDetector(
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
                            matches.length == 1 ? 'song matches' : 'songs match',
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
                  ),
                ),
              );
              final playAll = FilledButton(
                onPressed: matches.isEmpty
                    ? null
                    : () => queuePlayer.setQueue(matches, source: QueueSource.mix),
                child: const Text('Play all'),
              );
              final save = onSave == null
                  ? null
                  : TextButton.icon(
                      onPressed: onSave,
                      icon: const Icon(Icons.favorite_border_rounded, size: 18),
                      label: const Text('Save'),
                    );
              // At large text sizes, or in a narrow column (landscape), the
              // buttons go under the count instead of squeezing it.
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final stack =
                  scale > (save == null ? 1.7 : 1.3) ||
                  constraints.maxWidth < (save == null ? 240 : 330) * scale;
              if (stack) {
                return Padding(
                  padding: const EdgeInsets.only(right: 10, bottom: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [toggle, const SizedBox(height: 6), ?save, playAll],
                  ),
                );
              }
              return ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Row(
                  children: [
                    Expanded(child: toggle),
                    ?save,
                    const SizedBox(width: 4),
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
    void play() {
      if (isCurrent) {
        queuePlayer.togglePlayPause();
      } else {
        queuePlayer.setQueue(matches, startIndex: index, source: QueueSource.mix);
      }
    }

    final tags = song.tags.toList()..sort();
    return Semantics(
      container: true,
      button: true,
      label: [
        if (isCurrent) 'Now playing: ${song.title}' else song.title,
        if (tags.isNotEmpty) 'Tags: ${tags.join(', ')}',
      ].join('. '),
      hint: isCurrent ? null : 'Plays the mix from this song',
      onTap: play,
      excludeSemantics: true,
      child: _matchRowVisual(c, song, isCurrent, play),
    );
  }

  Widget _matchRowVisual(OrganicColors c, Song song, bool isCurrent, VoidCallback play) {
    return InkWell(
      onTap: play,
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
