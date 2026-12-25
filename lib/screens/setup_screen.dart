import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/json_file.dart';
import '../state/apple_music_store.dart';
import '../state/library_store.dart';
import '../theme/organic.dart';
import '../widgets/folder_actions.dart';
import '../widgets/organic.dart';
import 'apple_music_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';

/// First run: five short screens on how the app works, with adding music
/// as step 2. Shown once; Skip goes straight to the app.
class SetupScreen extends StatefulWidget {
  /// Opened again from the empty Library ("How does tagging work?"):
  /// finishing just goes back.
  final bool replay;

  const SetupScreen({super.key, this.replay = false});

  static const _file = JsonFile('setup.json');

  static Future<bool> isDone() async {
    final json = await _file.read();
    return json is Map && json['done'] == true;
  }

  static Future<void> markDone() => _file.write({'done': true});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  static const _steps = 5;
  final _pages = PageController();
  int _step = 0;
  bool _adding = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_step == _steps - 1) {
      _finish();
      return;
    }
    _pages.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  Future<void> _finish() async {
    await SetupScreen.markDone();
    if (!mounted) return;
    if (widget.replay) return Navigator.of(context).pop();
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const HomeScreen(),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );
  }

  Future<void> _addFolder() async {
    final library = context.read<LibraryStore>();
    final folder = await pickFolderWithFeedback(context);
    if (folder == null || !mounted) return;
    setState(() => _adding = true);
    await library.addFolder(folder);
    if (!mounted) return;
    setState(() => _adding = false);
    // Unless they moved on while the folder was being read.
    if (_step == 1) _next();
  }

  Future<void> _connectAppleMusic() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AppleMusicScreen()),
    );
    if (mounted && context.read<AppleMusicStore>().isConnected) _next();
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final appleMusic = context.watch<AppleMusicStore>();
    final pages = [
      _Step(
        art: const _SentenceArt(only: 'calm', never: 'hindi'),
        title: 'Your music, sorted your way',
        text: 'Tag your songs with anything: mood, language, a trip, a person. '
            'Then build a playlist from those tags in seconds.',
      ),
      _Step(
        art: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Option(
              icon: Icons.folder_open_rounded,
              title: 'Add a folder',
              text: Platform.isIOS || Platform.isAndroid
                  ? 'Pick your music folder, like your Syncthing folder. New files in it '
                        'are picked up by themselves.'
                  : 'Pick your music folder. New files in it are picked up by themselves.',
              busy: _adding,
              onTap: _addFolder,
            ),
            if (appleMusic.isSupported) ...[
              const SizedBox(height: 10),
              _Option(
                icon: Icons.music_note_rounded,
                title: 'Connect Apple Music',
                text: appleMusic.isConnected
                    ? 'Connected · ${songsText(appleMusic.songCount)}'
                    : 'Bring in your library and playlists. You can do this later in Settings.',
                onTap: _connectAppleMusic,
              ),
              const SizedBox(height: 10),
              Text(
                'You can use both.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: c.neutral700),
              ),
            ],
          ],
        ),
        title: 'Add your music',
        text: 'Start with the songs you already have. Nothing is uploaded anywhere.',
      ),
      const _Step(
        art: _TagArt(),
        title: 'Tag while it plays',
        text: 'Open the Tag tab and tap the tags that fit the song. Tap again to take one '
            'off. Tags are saved inside the song file, so they go wherever the file goes.',
      ),
      const _Step(
        art: _FaderArt(),
        title: 'Flip the faders',
        text: 'On the Mix tab, patch a tag into a fader, then slide it up or down. The '
            'playlist changes as you go.',
      ),
      _Step(
        art: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SentenceArt(only: 'road trip', any: 'sing-along', never: 'explicit'),
            if (Platform.isIOS) ...[
              const SizedBox(height: 14),
              Text(
                'Or just ask Siri: “Play road trip in Instant Playlist.”',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: c.neutral700),
              ),
            ],
          ],
        ),
        title: 'Play your mix',
        text: 'The sentence reads back what you picked. Hit Play all, or save the mix to '
            'come back to it.',
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 48,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _step == 0
                        ? null
                        : TextButton(onPressed: _finish, child: const Text('Skip')),
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    onPageChanged: (i) => setState(() => _step = i),
                    children: pages,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Step ${_step + 1} of $_steps',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: c.neutral700),
                      ),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: _step == 1 ? _addFolder : _next,
                        child: Text(switch (_step) {
                          0 => 'Get started',
                          1 => 'Choose a folder',
                          4 => 'Start listening',
                          _ => 'Next',
                        }),
                      ),
                      if (_step == 1)
                        TextButton(onPressed: _next, child: const Text('Not now')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final Widget art;
  final String title;
  final String text;

  const _Step({required this.art, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      children: [
        art,
        const SizedBox(height: 28),
        Text(title, style: Organic.headingStyle(30, height: 1.1)),
        const SizedBox(height: 10),
        Text(text, style: TextStyle(fontSize: 16, height: 1.4, color: c.neutral700)),
      ],
    );
  }
}

class _Option extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final bool busy;
  final VoidCallback onTap;

  const _Option({
    required this.icon,
    required this.title,
    required this.text,
    required this.onTap,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return SheetRow(
      filled: true,
      padding: const EdgeInsets.all(14),
      onTap: busy ? () {} : onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: c.accent2_200, shape: BoxShape.circle),
            child: busy
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(icon, color: c.accent2_800),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                const SizedBox(height: 2),
                Text(text, style: TextStyle(fontSize: 13, color: c.neutral700)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: c.neutral700),
        ],
      ),
    );
  }
}

/// "Play songs tagged [calm] but never [hindi]." in a card.
class _SentenceArt extends StatelessWidget {
  final String only;
  final String? any;
  final String never;

  const _SentenceArt({required this.only, this.any, required this.never});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    InlineSpan chip(String tag, Color color, {bool strike = false}) => WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
        child: Text(
          tag,
          style: Organic.headingStyle(17, color: c.neutral100, height: 1.2).copyWith(
            decoration: strike ? TextDecoration.lineThrough : null,
            decorationColor: c.neutral100,
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(32)),
      child: Text.rich(
        TextSpan(
          style: Organic.headingStyle(22, height: 1.7),
          children: [
            const TextSpan(text: 'Play songs tagged '),
            chip(only, c.accent2_600),
            if (any != null) ...[const TextSpan(text: ' and any of '), chip(any!, c.neutral500)],
            const TextSpan(text: ' but never '),
            chip(never, c.accent, strike: true),
            const TextSpan(text: '.'),
          ],
        ),
      ),
    );
  }
}

/// A few Tag pad tiles, one ticked.
class _TagArt extends StatelessWidget {
  const _TagArt();

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    Widget tile(String tag, int n, bool on) => Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: on ? c.accent2_600 : c.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tag, style: Organic.headingStyle(16, color: on ? c.neutral100 : c.text)),
                Text(
                  '$n songs',
                  style: TextStyle(fontSize: 11, color: on ? c.neutral100 : c.neutral700),
                ),
              ],
            ),
          ),
          if (on) Icon(Icons.check_circle_rounded, color: c.neutral100),
        ],
      ),
    );
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: tile('road trip', 6, true)),
            const SizedBox(width: 10),
            Expanded(child: tile('chill', 4, false)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: tile('workout', 3, false)),
            const SizedBox(width: 10),
            Expanded(child: tile('focus', 3, false)),
          ],
        ),
      ],
    );
  }
}

/// Three faders at ONLY, ANY and NO, with what each means.
class _FaderArt extends StatelessWidget {
  const _FaderArt();

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    Widget fader(String word, String tag, double top, Color color, String meaning) => Expanded(
      child: Column(
        children: [
          Container(
            width: 42,
            height: 120,
            decoration: BoxDecoration(color: c.neutral200, borderRadius: BorderRadius.circular(999)),
            child: Stack(
              children: [
                Positioned(
                  left: 3,
                  top: top,
                  child: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    child: Text(
                      word,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: c.neutral100,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(tag, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            meaning,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: c.neutral700),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(32)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          fader('ONLY', 'road trip', 3, c.accent2_600, 'every song must have it'),
          fader('ANY', 'sing-along', 42, c.neutral500, 'at least one of these'),
          fader('NO', 'explicit', 81, c.accent, 'never play these'),
        ],
      ),
    );
  }
}
