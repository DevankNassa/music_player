import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/apple_services.dart';
import '../state/apple_music_store.dart';
import '../theme/organic.dart';
import '../widgets/organic.dart';
import 'settings_screen.dart';

/// Connect Apple Music, choose what to bring in, and the three things that
/// can go wrong: access turned off, no subscription, iCloud off.
class AppleMusicScreen extends StatefulWidget {
  const AppleMusicScreen({super.key});

  @override
  State<AppleMusicScreen> createState() => _AppleMusicScreenState();
}

class _AppleMusicScreenState extends State<AppleMusicScreen> {
  bool _connecting = false;

  /// "Use my files only" was tapped on the no-subscription card.
  bool _subscriptionDismissed = false;

  Future<void> _connect() async {
    setState(() => _connecting = true);
    await context.read<AppleMusicStore>().connect();
    if (mounted) setState(() => _connecting = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final store = context.watch<AppleMusicStore>();

    final Widget? problem = switch (store) {
      _ when store.isDenied => _ProblemCard(
        icon: Icons.lock_outline_rounded,
        title: 'Access is turned off',
        text: 'Instant Playlist can’t see your Apple Music library. Turn on “Media & Apple '
            'Music” for Instant Playlist in Settings.',
        action: 'Open Settings',
        onAction: AppleMusicService.openSettings,
        secondary: 'Not now',
        onSecondary: () => Navigator.of(context).maybePop(),
      ),
      _ when store.isConnected && store.canPlayCatalog == false && !_subscriptionDismissed =>
        _ProblemCard(
          icon: Icons.music_off_rounded,
          title: 'Apple Music needs a subscription',
          text: 'Without one, only songs you bought from iTunes can play here. Your library '
              'and playlists still show up for tagging.',
          action: 'Get Apple Music',
          onAction: AppleMusicService.openSubscribe,
          secondary: 'Use my files only',
          onSecondary: () {
            store.disconnect();
            setState(() => _subscriptionDismissed = true);
          },
        ),
      _ when store.isConnected && store.cloudOff && !store.cloudWarningDismissed => _ProblemCard(
        icon: Icons.cloud_off_rounded,
        title: 'Tags won’t sync',
        text: 'You’re not signed in to iCloud, so tags on Apple Music songs stay on this '
            'iPhone. They’re lost if you delete the app.',
        action: 'Open iCloud settings',
        onAction: CloudTagsService.openSettings,
        secondary: 'Keep them on this iPhone',
        onSecondary: store.dismissCloudWarning,
      ),
      _ => null,
    };

    return SettingsPage(
      title: 'Apple Music',
      children: [
        if (problem != null) ...[
          problem,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'Your own music files keep working either way.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: c.neutral700),
            ),
          ),
        ],
        if (!store.isConnected && !store.isDenied) ...[
          const _Point(
            icon: Icons.library_music_outlined,
            title: 'Your library and playlists',
            text: 'Songs you’ve added in Apple Music show up next to your files.',
          ),
          const _Point(
            icon: Icons.sell_outlined,
            title: 'Tag them like any song',
            text: iCloudTagsEnabled
                ? 'Apple Music songs can’t be written to, so their tags are kept in the app '
                      'and synced with iCloud.'
                : 'Apple Music songs can’t be written to, so their tags are kept in the app, '
                      'on this iPhone.',
          ),
          const _Point(
            icon: Icons.tune_rounded,
            title: 'Mix both together',
            text: 'A mix can play your files and Apple Music songs in one queue.',
          ),
          const SizedBox(height: 4),
          FilledButton(
            onPressed: _connecting || !store.isSupported ? null : _connect,
            child: Text(_connecting ? 'Connecting…' : 'Connect Apple Music'),
          ),
          Text(
            store.isSupported
                ? 'Needs an Apple Music subscription. iOS will ask once.'
                : 'Needs iOS 16 or later.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: c.neutral700),
          ),
        ],
        if (store.isConnected) ...[
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            decoration: BoxDecoration(
              color: c.accent2_100,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: c.accent2_700),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    store.loading
                        ? 'Connected · loading songs…'
                        : 'Connected · ${songsText(store.songCount)}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(onPressed: store.disconnect, child: const Text('Disconnect')),
              ],
            ),
          ),
          SectionHeader(
            'Bring in',
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
            note: store.cloud == CloudStatus.available ? 'Tags kept in iCloud' : null,
          ),
          SettingsCard(
            children: [
              SwitchListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                title: const Text('Library songs'),
                subtitle: const Text('Every song you’ve added to your library'),
                value: store.includeLibrary,
                onChanged: store.setIncludeLibrary,
              ),
              for (final p in store.playlists)
                SwitchListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                  title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  value: store.playlistIds.contains(p.id),
                  onChanged: (_) => store.togglePlaylist(p.id),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              iCloudTagsEnabled
                  ? 'Apple Music songs can’t be written to, so their tags are kept in the app and '
                        'synced with iCloud. Disconnecting keeps their tags for next time.'
                  : 'Apple Music songs can’t be written to, so their tags are kept in the app, on '
                        'this iPhone. Disconnecting keeps them for next time; deleting the app '
                        'removes them.',
              style: TextStyle(fontSize: 12, color: c.neutral700),
            ),
          ),
          if (store.cloudError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'iCloud: ${store.cloudError}',
                style: TextStyle(fontSize: 12, color: c.accent700),
              ),
            ),
        ],
      ],
    );
  }
}

class _Point extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _Point({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RowIcon(icon: icon, background: c.accent2_200, foreground: c.accent2_800),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 2),
                Text(text, style: TextStyle(fontSize: 13, color: c.neutral700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProblemCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final String action;
  final VoidCallback onAction;
  final String secondary;
  final VoidCallback onSecondary;

  const _ProblemCard({
    required this.icon,
    required this.title,
    required this.text,
    required this.action,
    required this.onAction,
    required this.secondary,
    required this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: RowIcon(icon: icon, background: c.accent200, foreground: c.accent800),
          ),
          const SizedBox(height: 12),
          Text(title, style: Organic.headingStyle(22)),
          const SizedBox(height: 6),
          Text(text, style: TextStyle(fontSize: 14, height: 1.4, color: c.neutral700)),
          const SizedBox(height: 16),
          FilledButton(onPressed: onAction, child: Text(action)),
          TextButton(onPressed: onSecondary, child: Text(secondary)),
        ],
      ),
    );
  }
}
