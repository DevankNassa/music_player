import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../state/apple_music_store.dart';
import '../state/library_store.dart';
import '../state/saved_mixes.dart';
import '../state/tag_pad_settings.dart';
import '../state/theme_settings.dart';
import '../theme/organic.dart';
import '../widgets/folder_actions.dart';
import '../widgets/organic.dart';
import 'apple_music_screen.dart';
import 'bulk_suggest_screen.dart';
import 'pinned_tags_screen.dart';
import 'saved_mixes_screen.dart';
import 'siri_screen.dart';

String songsText(int n) => '$n ${n == 1 ? 'song' : 'songs'}';

/// Settings, opened from the gear in the Library header: light or dark
/// appearance, the watched music folders and how the Tag pad orders tags.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final Set<String> _scanning = {};

  Future<void> _addFolder() async {
    final libraryStore = context.read<LibraryStore>();
    final folder = await pickFolderWithFeedback(context);
    if (folder == null || !mounted) return;
    setState(() => _scanning.add(folder));
    await libraryStore.addFolder(folder);
    if (mounted) setState(() => _scanning.remove(folder));
  }

  Future<void> _removeFolder(String folder) async {
    final libraryStore = context.read<LibraryStore>();
    final confirmed = await showOrganicConfirm(
      context: context,
      title: 'Remove this folder?',
      body:
          '${_folderName(folder)}\n\nIts ${songsText(libraryStore.songCountIn(folder))} leave '
          'your library and stop updating. Their tags are kept, so they come back tagged '
          "if you add the folder again. Files on your phone aren't deleted.",
      action: 'Remove',
    );
    if (confirmed) await libraryStore.removeFolder(folder);
  }

  void _push(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  String _folderName(String folder) {
    if (folder == context.read<LibraryStore>().builtInFolder) {
      return Platform.isIOS ? 'Instant Playlist (Files app)' : 'App folder';
    }
    return p.basename(folder);
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final libraryStore = context.watch<LibraryStore>();
    final tagPad = context.watch<TagPadSettings>();
    final folders = libraryStore.watchedFolders;
    final pinned = tagPad.pinned;
    final appleMusic = context.watch<AppleMusicStore>();
    final savedMixes = context.watch<SavedMixes>();

    return SettingsPage(
      title: 'Settings',
      children: [
        const SectionHeader('Appearance'),
        const _ThemePicker(),
        const SizedBox(height: 10),
        const _DiscColourRow(),
        const _ContrastRow(),
        SectionHeader(
          'Music folders',
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
          note: '${folders.length} watched',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
          child: Text(
            'New files in these folders are added to your library automatically.',
            style: TextStyle(fontSize: 13, color: c.neutral700),
          ),
        ),
        SettingsCard(
          children: [
            for (final folder in folders)
              _FolderRow(
                key: ValueKey(folder),
                name: _folderName(folder),
                detail: _scanning.contains(folder)
                    ? null
                    : songsText(libraryStore.songCountIn(folder)),
                onRemove: folder == libraryStore.builtInFolder ? null : () => _removeFolder(folder),
              ),
            Semantics(
              container: true,
              button: true,
              label: 'Add folders',
              onTap: _addFolder,
              excludeSemantics: true,
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _addFolder,
                  hoverColor: c.accent100,
                  highlightColor: c.accent100,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        DashedOutline(
                          radius: 20,
                          color: c.accent400,
                          strokeWidth: 2,
                          child: SizedBox.square(
                            dimension: 40,
                            child: Icon(Icons.add_rounded, size: 22, color: c.accent700),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Add folders',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: c.accent700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (appleMusic.isSupported) ...[
          const SectionHeader('Apple Music', padding: EdgeInsets.fromLTRB(8, 12, 8, 0)),
          SettingsCard(
            children: [
              SettingsLinkRow(
                icon: Icons.music_note_rounded,
                title: 'Apple Music',
                detail: appleMusic.isConnected
                    ? 'Connected · ${songsText(appleMusic.songCount)}'
                    : appleMusic.isDenied
                    ? 'Access is turned off'
                    : 'Not connected',
                isNew: !appleMusic.isConnected,
                onTap: () => _push(const AppleMusicScreen()),
              ),
            ],
          ),
        ],
        const SectionHeader('Tagging and mixes', padding: EdgeInsets.fromLTRB(8, 12, 8, 0)),
        SettingsCard(
          children: [
            SettingsLinkRow(
              icon: Icons.push_pin_outlined,
              title: 'Pinned tags',
              detail: pinned.isEmpty
                  ? 'None · all tags sorted ${tagPad.sort == TagSort.mostUsed ? 'by use' : 'A–Z'}'
                  : '${pinned.length} pinned · ${pinned.take(3).join(', ')}'
                        '${pinned.length > 3 ? '…' : ''}',
              onTap: () => _push(const PinnedTagsScreen()),
            ),
            if (Platform.isIOS)
              SettingsLinkRow(
                icon: Icons.auto_awesome_rounded,
                title: 'Suggested tags',
                detail: 'Listen to your songs and suggest tags',
                isNew: true,
                onTap: () => _push(const BulkSuggestScreen()),
              ),
            SettingsLinkRow(
              icon: Icons.favorite_border_rounded,
              title: 'Saved mixes',
              detail: savedMixes.mixes.isEmpty
                  ? 'None yet · save one from the Mix tab'
                  : '${savedMixes.mixes.length} saved · '
                        '${savedMixes.mixes.take(3).map((m) => m.name).join(', ')}',
              isNew: true,
              onTap: () => _push(const SavedMixesScreen()),
            ),
            if (Platform.isIOS)
              SettingsLinkRow(
                icon: Icons.mic_none_rounded,
                title: 'Siri & Shortcuts',
                detail: 'Play a mix by asking',
                isNew: true,
                onTap: () => _push(const SiriScreen()),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Instant Playlist 1.2',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: c.neutral700),
          ),
        ),
      ],
    );
  }
}

class _FolderRow extends StatelessWidget {
  final String name;

  /// Song count, or null while the folder is still being scanned.
  final String? detail;
  final VoidCallback? onRemove;

  const _FolderRow({super.key, required this.name, required this.detail, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 10, onRemove == null ? 12 : 6, 10),
      child: Row(
        children: [
          RowIcon(icon: Icons.folder_rounded, background: c.accent2_200, foreground: c.accent2_800),
          const SizedBox(width: 12),
          Expanded(
            // "Music, 240 songs" as one item.
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  Text(
                    detail ?? 'Scanning…',
                    style: TextStyle(
                      fontSize: 12,
                      color: detail == null ? c.accent700 : c.neutral700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove folder $name',
              icon: const Icon(Icons.close_rounded),
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}

/// A settings row that opens another page: round icon, title, a muted
/// detail line, an optional "New" badge and a chevron.
class SettingsLinkRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;
  final bool isNew;
  final VoidCallback onTap;

  const SettingsLinkRow({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
    this.isNew = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    // One VoiceOver item: "Pinned tags, 2 pinned · chill, rain, button".
    return Semantics(
      container: true,
      button: true,
      label: title,
      value: [if (isNew) 'New', detail].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: _linkRow(c),
    );
  }

  Widget _linkRow(OrganicColors c) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: c.accent100,
        highlightColor: c.accent100,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              RowIcon(icon: icon, background: c.accent200, foreground: c.accent800),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                          ),
                        ),
                        if (isNew) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                            decoration: BoxDecoration(
                              color: c.accent2_200,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'New',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: c.accent2_800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.neutral700),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.neutral700),
            ],
          ),
        ),
      ),
    );
  }
}

class RowIcon extends StatelessWidget {
  final IconData icon;
  final Color background;
  final Color foreground;

  const RowIcon({
    super.key,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Icon(icon, size: 20, color: foreground),
    );
  }
}

/// A pushed settings page: back button, big heading, scrolling content.
class SettingsPage extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const SettingsPage({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 14, 4),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Semantics(
                          container: true,
                          header: true,
                          child: Text(title, style: Organic.headingStyle(30)),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                    children: [
                      for (final (i, child) in children.indexed) ...[
                        if (i > 0) const SizedBox(height: 12),
                        child,
                      ],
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

/// Surface-coloured rounded group of rows.
class SettingsCard extends StatelessWidget {
  final List<Widget> children;

  const SettingsCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const SizedBox(height: 2),
            child,
          ],
        ],
      ),
    );
  }
}

/// Three small previews of the app (follow the system, light, dark); tapping
/// one switches theme straight away.
/// "Disc colour: from album art" switch.
class _DiscColourRow extends StatelessWidget {
  const _DiscColourRow();

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final theme = context.watch<ThemeSettings>();
    return SettingsCard(
      children: [
        _SwitchRow(
          icon: Icons.album_outlined,
          iconBackground: c.accent2_200,
          iconForeground: c.accent2_800,
          title: 'Disc colour from album art',
          subtitle: 'Songs without cover art keep the sage disc.',
          value: theme.discFromArt,
          onChanged: theme.setDiscFromArt,
        ),
      ],
    );
  }
}

/// "Stronger contrast" switch: the Increase Contrast palette, always on.
class _ContrastRow extends StatelessWidget {
  const _ContrastRow();

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final theme = context.watch<ThemeSettings>();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SettingsCard(
        children: [
          _SwitchRow(
            icon: Icons.contrast_rounded,
            iconBackground: c.accent200,
            iconForeground: c.accent800,
            title: 'Stronger contrast',
            subtitle:
                'Darker colours and outlines. Also on whenever Increase Contrast is on '
                "in your phone's settings.",
            value: theme.strongContrast,
            onChanged: theme.setStrongContrast,
          ),
        ],
      ),
    );
  }
}

/// A settings row with a switch. To VoiceOver the whole row is one switch,
/// named by its title, with the subtitle as its hint.
class _SwitchRow extends StatelessWidget {
  final IconData icon;
  final Color iconBackground;
  final Color iconForeground;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.icon,
    required this.iconBackground,
    required this.iconForeground,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  void _set(bool to) {
    HapticFeedback.selectionClick();
    onChanged(to);
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Semantics(
      container: true,
      toggled: value,
      label: title,
      hint: subtitle,
      onTap: () => _set(!value),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        child: Row(
          children: [
            RowIcon(icon: icon, background: iconBackground, foreground: iconForeground),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  Text(subtitle, style: TextStyle(fontSize: 12, color: c.neutral700)),
                ],
              ),
            ),
            Switch(value: value, onChanged: _set),
          ],
        ),
      ),
    );
  }
}

class _ThemePicker extends StatelessWidget {
  const _ThemePicker();

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeSettings>();
    Widget option(ThemeMode mode, String label, List<OrganicColors> palettes) => Expanded(
      child: _ThemeOption(
        label: label,
        palettes: palettes,
        selected: theme.mode == mode,
        onTap: () {
          HapticFeedback.selectionClick();
          theme.setMode(mode);
        },
      ),
    );
    return Row(
      children: [
        option(ThemeMode.system, 'System', const [OrganicColors.light, OrganicColors.dark]),
        const SizedBox(width: 10),
        option(ThemeMode.light, 'Light', const [OrganicColors.light]),
        const SizedBox(width: 10),
        option(ThemeMode.dark, 'Dark', const [OrganicColors.dark]),
      ],
    );
  }
}

class _ThemeOption extends StatelessWidget {
  final String label;

  /// One palette, or two for "System", drawn as side-by-side halves.
  final List<OrganicColors> palettes;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOption({
    required this.label,
    required this.palettes,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label theme',
      excludeSemantics: true,
      child: PressScale(
        scale: 0.96,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
            decoration: BoxDecoration(
              color: selected ? c.accent100 : c.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: selected ? c.accent : Colors.transparent, width: 2),
            ),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: 78,
                    child: Row(children: [for (final p in palettes) Expanded(child: _MiniApp(p))]),
                  ),
                ),
                const SizedBox(height: 9),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (selected) ...[
                      Icon(Icons.check_circle_rounded, size: 15, color: c.accent700),
                      const SizedBox(width: 4),
                    ],
                    // Wraps rather than spilling out at large text sizes.
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: selected ? c.accent700 : c.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A thumbnail of the app in palette [p]: a heading, two song rows and the
/// dark mini-player with its accent play button.
class _MiniApp extends StatelessWidget {
  final OrganicColors p;

  const _MiniApp(this.p);

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, Color color, {double height = 5}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
    );
    return ColoredBox(
      color: p.bg,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          maxWidth: double.infinity,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 10, 0, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                bar(26, p.text, height: 6),
                const SizedBox(height: 8),
                bar(40, p.surface, height: 8),
                const SizedBox(height: 5),
                bar(32, p.accent2_400, height: 8),
                const SizedBox(height: 9),
                Container(
                  width: 46,
                  height: 16,
                  padding: const EdgeInsets.all(3),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: p.card,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: p.cardEdge),
                  ),
                  child: Container(
                    width: 10,
                    decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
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
