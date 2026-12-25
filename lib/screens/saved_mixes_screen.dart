import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/saved_mix.dart';
import '../state/filtering.dart';
import '../state/library_store.dart';
import '../state/mix_state.dart';
import '../state/queue_player.dart';
import '../state/saved_mixes.dart';
import '../state/siri_controller.dart';
import '../theme/organic.dart';
import '../widgets/organic.dart';
import '../widgets/save_mix_sheet.dart';
import 'settings_screen.dart';

/// Plays [mix]: sets the Mix tab's faders to it and queues its songs,
/// shuffled. Returns how many songs matched.
Future<int> playSavedMix(BuildContext context, SavedMix mix) async {
  final library = context.read<LibraryStore>();
  final player = context.read<QueuePlayer>();
  context.read<MixState>().applyMix(mix);
  final matches = applyFilters(library.songs, mix.toSwitches());
  if (matches.isNotEmpty) {
    await player.setQueue([...matches]..shuffle(), source: QueueSource.mix, shuffled: true);
  }
  return matches.length;
}

/// The mixes saved from the Mix tab. Tap to play; swipe left to rename or
/// delete.
class SavedMixesScreen extends StatelessWidget {
  const SavedMixesScreen({super.key});

  Future<void> _play(BuildContext context, SavedMix mix) async {
    final messenger = ScaffoldMessenger.of(context);
    final n = await playSavedMix(context, mix);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          n == 0 ? 'No songs match ${mix.name} yet.' : 'Playing ${mix.name} · ${songsText(n)}',
        ),
      ),
    );
  }

  Future<void> _rename(BuildContext context, SavedMix mix) async {
    final saved = context.read<SavedMixes>();
    final name = await showSaveMixSheet(
      context,
      suggested: mix.name,
      title: 'Rename mix',
      action: 'Rename',
    );
    if (name == null || saved.rename(mix, name) || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('You already have a mix called “${name.trim()}”.')),
    );
  }

  Future<void> _delete(BuildContext context, SavedMix mix) async {
    final saved = context.read<SavedMixes>();
    final ok = await showOrganicConfirm(
      context: context,
      title: 'Delete ${mix.name}?',
      body: 'The mix is removed${Platform.isIOS ? ' and Siri stops knowing it' : ''}. '
          'Your songs and tags aren’t changed.',
      action: 'Delete',
    );
    if (ok) saved.delete(mix);
  }

  Future<void> _showOptions(BuildContext context, SavedMix mix) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Rename'),
              onTap: () => Navigator.of(sheet).pop('rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Delete'),
              onTap: () => Navigator.of(sheet).pop('delete'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'rename':
        await _rename(context, mix);
      case 'delete':
        await _delete(context, mix);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final saved = context.watch<SavedMixes>();
    final library = context.watch<LibraryStore>();
    final mixes = saved.mixes;

    return SettingsPage(
      title: 'Saved mixes',
      children: [
        if (mixes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 24),
            child: Text(
              'No saved mixes yet. Set up the faders on the Mix tab, then tap Save.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.neutral700, height: 1.4),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'Tap to play. Swipe left to rename or delete.',
              style: TextStyle(fontSize: 13, color: c.neutral700),
            ),
          ),
          SettingsCard(
            children: [
              for (final mix in mixes)
                Dismissible(
                  key: ValueKey(mix.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 16),
                    decoration: BoxDecoration(
                      color: c.accent200,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Icon(Icons.edit_outlined, color: c.accent800),
                        const SizedBox(width: 20),
                        Icon(Icons.delete_outline_rounded, color: c.accent800),
                      ],
                    ),
                  ),
                  confirmDismiss: (_) async {
                    await _showOptions(context, mix);
                    return false;
                  },
                  child: _MixRow(
                    mix: mix,
                    count: applyFilters(library.songs, mix.toSwitches()).length,
                    onTap: () => _play(context, mix),
                    onOptions: () => _showOptions(context, mix),
                  ),
                ),
            ],
          ),
          if (Platform.isIOS)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'Siri knows every saved mix by name: “Play ${mixes.first.name} in Instant '
                'Playlist.”',
                style: TextStyle(fontSize: 12, color: c.neutral700),
              ),
            ),
        ],
      ],
    );
  }
}

class _MixRow extends StatelessWidget {
  final SavedMix mix;
  final int count;
  final VoidCallback onTap;

  /// Swiping can't be done with VoiceOver or a keyboard, so there's a button.
  final VoidCallback onOptions;

  const _MixRow({
    required this.mix,
    required this.count,
    required this.onTap,
    required this.onOptions,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return SheetRow(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          RowIcon(
            icon: Icons.play_arrow_rounded,
            background: c.accent2_200,
            foreground: c.accent2_800,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mix.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                ),
                Text(
                  '${describeFaders(mix.faders)} · ${songsText(count)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: c.neutral700),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Rename or delete ${mix.name}',
            icon: Icon(Icons.more_horiz_rounded, color: c.neutral700),
            onPressed: onOptions,
          ),
        ],
      ),
    );
  }
}
