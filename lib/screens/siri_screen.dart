import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/saved_mixes.dart';
import '../state/siri_controller.dart';
import '../theme/organic.dart';
import '../widgets/organic.dart';
import 'settings_screen.dart';

/// What Siri, the Shortcuts app and the Action button can do. The phrases
/// are App Shortcuts (ios/Runner/AppIntents.swift), so they work without
/// any setup; this page just says what they are.
class SiriScreen extends StatelessWidget {
  const SiriScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final mixes = context.watch<SavedMixes>().mixes;
    final example = mixes.isEmpty ? 'road trip' : mixes.first.name;

    return SettingsPage(
      title: 'Siri & Shortcuts',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            'These work straight away. Say them to Siri, or find them in the Shortcuts app.',
            style: TextStyle(fontSize: 13, color: c.neutral700),
          ),
        ),
        SettingsCard(
          children: [
            _Phrase(
              title: 'Play a mix',
              phrase: '“Play $example in Instant Playlist”',
              text: 'A saved mix by name, or a tag: “Play chill in Instant Playlist.”',
            ),
            const _Phrase(
              title: 'Tag this song',
              phrase: '“Tag this song in Instant Playlist”',
              text: 'Siri asks which tag and adds it to the song that’s playing.',
            ),
            const _Phrase(
              title: 'Shuffle my library',
              phrase: '“Shuffle Instant Playlist”',
              text: 'Every song, in a random order.',
            ),
          ],
        ),
        SectionHeader(
          'Saved mixes',
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
          note: mixes.isEmpty ? null : '${mixes.length} in Siri',
        ),
        if (mixes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'Save a mix on the Mix tab and Siri learns its name.',
              style: TextStyle(fontSize: 13, color: c.neutral700),
            ),
          )
        else
          SettingsCard(
            children: [
              for (final mix in mixes)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mix.name,
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                            ),
                            Text(
                              describeFaders(mix.faders),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: c.neutral700),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.check_rounded, size: 16, color: c.accent2_700),
                      const SizedBox(width: 4),
                      Text(
                        'In Siri',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.accent2_700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        const SectionHeader('Action button', padding: EdgeInsets.fromLTRB(8, 12, 8, 0)),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(28)),
          child: Text(
            'On iPhone 15 Pro and later: Settings › Action Button › Shortcut, then pick '
            '“Play a mix” and choose a saved mix. One press starts it, even from the Lock '
            'Screen.',
            style: TextStyle(fontSize: 14, height: 1.4, color: c.neutral700),
          ),
        ),
      ],
    );
  }
}

class _Phrase extends StatelessWidget {
  final String title;
  final String phrase;
  final String text;

  const _Phrase({required this.title, required this.phrase, required this.text});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RowIcon(icon: Icons.mic_none_rounded, background: c.accent200, foreground: c.accent800),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 2),
                Text(phrase, style: Organic.headingStyle(15, color: c.accent700)),
                const SizedBox(height: 2),
                Text(text, style: TextStyle(fontSize: 12, color: c.neutral700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
