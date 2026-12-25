import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../layout/screen_layout.dart';
import '../models/song.dart';
import '../state/queue_player.dart';
import '../theme/organic.dart';
import '../widgets/accessibility.dart';
import '../widgets/disc.dart';
import '../widgets/now_playing_bar.dart';
import '../widgets/playback_controls.dart';
import '../widgets/seek_bar.dart';
import 'filter_switches_screen.dart';
import 'library_screen.dart';
import 'player_screen.dart';
import 'quick_tag_screen.dart';
import 'settings_screen.dart';

/// The app's frame: the four tabs, the mini-player dock, and the Player
/// that slides up out of the dock. How they're arranged depends on the
/// [ScreenLayout] the window gets:
///
/// * narrow: tabs along the bottom, the dock floating above them.
/// * short (iPhone landscape): a tab rail on the left; Library shows the
///   song playing in a side column.
/// * medium (iPad portrait): the tab rail, one wider column, the dock.
/// * wide (iPad landscape): a sidebar, the open screen, and the Player in
///   a pane beside Library and Mix.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  int _index = 0;

  /// Runs each time the tab changes: the new tab fades and settles in.
  late final AnimationController _arrive = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: 1,
  );
  late final Animation<double> _arriveCurve = CurvedAnimation(
    parent: _arrive,
    curve: Curves.easeOutCubic,
  );

  /// The Player opened from the dock, over the tab you were on: 0 is closed
  /// (tucked into the dock), 1 is open. Dragging it down moves it back.
  late final AnimationController _sheet = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  bool get _sheetShown => _sheet.value > 0 || _sheet.isAnimating;

  static const _libraryTab = 0;
  static const _playerTab = 1;
  static const _tagTab = 2;
  static const _mixTab = 3;
  static const _tabs = ['Library', 'Player', 'Tag', 'Mix'];

  /// One key per tab, so a screen keeps its state (a search, the faders)
  /// when turning the device moves it to a different spot in the layout.
  final _keys = List.generate(_tabs.length, (_) => GlobalKey());

  late final StreamSubscription<Song> _skipped;

  @override
  void initState() {
    super.initState();
    _sheet.addListener(() => setState(() {}));
    HardwareKeyboard.instance.addHandler(_onKey);
    _skipped = context.read<QueuePlayer>().skipped.listen((song) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Couldn’t play “${song.title}” from Apple Music. '
            'Check your connection and subscription.',
          ),
        ),
      );
    });
  }

  /// App-wide keys: Space plays or pauses when no control has keyboard
  /// focus (a focused button keeps Space for itself), and Escape closes a
  /// Player opened from the dock.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape && _sheetShown) {
      _closePlayer();
      return true;
    }
    if (key == LogicalKeyboardKey.space && !_controlHasFocus()) {
      final queuePlayer = context.read<QueuePlayer>();
      if (queuePlayer.currentSong == null) return false;
      HapticFeedback.mediumImpact();
      queuePlayer.togglePlayPause();
      return true;
    }
    return false;
  }

  /// Whether a text field or a control that Space would press has focus.
  static bool _controlHasFocus() {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null) return false;
    if (focused.findAncestorStateOfType<EditableTextState>() != null) return true;
    final activate = Actions.maybeFind<ActivateIntent>(focused);
    return activate != null && activate.isEnabled(const ActivateIntent());
  }

  void _select(int index) {
    if (_sheetShown) _closePlayer(instant: true);
    if (index == _index) return;
    HapticFeedback.selectionClick();
    setState(() => _index = index);
    _arrive.forward(from: 0);
  }

  /// The dock grows into the Player. Under Reduce Motion it just appears.
  void _openPlayer() {
    if (ScreenLayout.of(context) == ScreenLayout.wide) {
      // The Player is already on screen beside Library and Mix.
      if (_index == _tagTab) _select(_libraryTab);
      return;
    }
    if (_index == _playerTab) return;
    HapticFeedback.selectionClick();
    if (reduceMotion(context)) {
      _sheet.value = 1;
    } else {
      _sheet.animateTo(1, curve: Curves.easeOutCubic);
    }
  }

  void _closePlayer({bool instant = false}) {
    if (instant || reduceMotion(context)) {
      _sheet.value = 0;
    } else {
      _sheet.animateBack(0, curve: Curves.easeInCubic);
    }
  }

  void _pullPlayer(double dy) {
    final height = MediaQuery.sizeOf(context).height;
    _sheet.value = (_sheet.value - dy / height).clamp(0.0, 1.0);
  }

  /// Let go past a third of the way down and the Player drops back into
  /// the dock; otherwise it springs back up.
  void _releasePlayer(double velocity) {
    if (_sheet.value < 0.67 || velocity > 700) {
      _closePlayer();
    } else {
      _sheet.animateTo(1, curve: Curves.easeOutCubic);
    }
  }

  void _openSettings() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _skipped.cancel();
    _arrive.dispose();
    _sheet.dispose();
    super.dispose();
  }

  Widget _screen(int tab) => switch (tab) {
    _libraryTab => LibraryScreen(key: _keys[tab]),
    _playerTab => PlayerScreen(key: _keys[tab]),
    _tagTab => QuickTagScreen(key: _keys[tab]),
    _ => FilterSwitchesScreen(key: _keys[tab]),
  };

  /// The new tab fades in and settles; under Reduce Motion it only fades.
  Widget _arriving(Widget child) => FadeTransition(
    opacity: _arriveCurve,
    child: reduceMotion(context)
        ? child
        : SlideTransition(
            position: Tween(begin: const Offset(0, 0.012), end: Offset.zero).animate(_arriveCurve),
            child: child,
          ),
  );

  @override
  Widget build(BuildContext context) {
    final layout = ScreenLayout.of(context);
    return PopScope(
      // Back closes a Player opened from the dock before it leaves the app.
      canPop: !_sheetShown,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closePlayer();
      },
      child: switch (layout) {
        ScreenLayout.wide => _buildWide(context),
        _ => _buildTabbed(context, layout),
      },
    );
  }

  /// Narrow, short and medium: one tab at a time, with the tabs along the
  /// bottom or in a rail.
  Widget _buildTabbed(BuildContext context, ScreenLayout layout) {
    final c = Organic.of(context);
    final queuePlayer = context.watch<QueuePlayer>();
    final hasSong = queuePlayer.currentSong != null;
    // Library in landscape shows the song in its own side column instead.
    final sidePanel =
        layout == ScreenLayout.short && _index == _libraryTab && hasSong && !_sheetShown;
    // Player and Tag have their own full player UI built in; showing the
    // dock there too would just duplicate it.
    final showDock = (_index == _libraryTab || _index == _mixTab) && !sidePanel;
    final maxWidth = switch (layout) {
      ScreenLayout.narrow => 560.0,
      ScreenLayout.medium => 760.0,
      _ => double.infinity,
    };
    final selectedTab = _sheet.value > 0.5 ? _playerTab : _index;

    Widget content = Stack(
      children: [
        Positioned.fill(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: _arriving(
                IndexedStack(
                  index: _index,
                  children: [for (var i = 0; i < _tabs.length; i++) _screen(i)],
                ),
              ),
            ),
          ),
        ),
        if (showDock)
          Positioned(
            left: 0,
            right: 0,
            bottom: 12,
            child: Align(
              // In landscape the dock sits under Mix's right-hand column.
              alignment: layout == ScreenLayout.short
                  ? Alignment.bottomRight
                  : Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: layout == ScreenLayout.short ? 420 : 560),
                child: SafeArea(
                  top: false,
                  bottom: false,
                  left: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Opacity(
                      // The dock hands over to the Player as it slides up.
                      opacity: (1 - _sheet.value * 2).clamp(0.0, 1.0),
                      child: NowPlayingBar(queuePlayer: queuePlayer, onOpen: _openPlayer),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (_sheetShown) _playerSheet(context),
      ],
    );

    if (sidePanel) {
      content = Row(
        children: [
          Expanded(child: content),
          SizedBox(
            width: 300,
            child: _NowPlayingPanel(queuePlayer: queuePlayer, onOpen: _openPlayer),
          ),
        ],
      );
    }

    if (layout.hasRail) {
      return Scaffold(
        body: Row(
          children: [
            _TabRail(
              tabs: _tabs,
              selected: selectedTab,
              onSelected: _select,
              onSettings: layout == ScreenLayout.medium ? _openSettings : null,
            ),
            VerticalDivider(width: 1, color: c.divider),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Scaffold(
      body: content,
      bottomNavigationBar: _TabBar(tabs: _tabs, selected: selectedTab, onSelected: _select),
    );
  }

  /// The Player sliding up from the dock, over the tab you were on.
  Widget _playerSheet(BuildContext context) {
    final c = Organic.of(context);
    final t = Curves.easeOut.transform(_sheet.value);
    // To VoiceOver the Player is its own screen: focus moves into it, the
    // tab and dock behind it are hidden, and a two-finger scrub closes it.
    return Positioned.fill(
      child: BlockSemantics(
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: 'Player',
          onDismiss: _closePlayer,
          child: FractionalTranslation(
            translation: Offset(0, 1 - _sheet.value),
            child: ClipRRect(
              // Corners round off as it's pulled down, like a card.
              borderRadius: BorderRadius.vertical(top: Radius.circular(32 * (1 - t))),
              child: ColoredBox(
                color: c.bg,
                child: PlayerScreen(
                  onClose: _closePlayer,
                  onPull: _pullPlayer,
                  onRelease: _releasePlayer,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Wide: sidebar, then the open screen, with the Player beside Library
  /// and Mix. Tag has its own transport, so it gets the whole width.
  Widget _buildWide(BuildContext context) {
    final c = Organic.of(context);
    final main = _index == _playerTab ? _libraryTab : _index;
    final showPlayer = main != _tagTab;
    return Scaffold(
      body: Row(
        children: [
          _Sidebar(
            selected: main,
            onSelected: _select,
            onSettings: _openSettings,
            onOpenPlayer: _openPlayer,
            playerShown: showPlayer,
          ),
          VerticalDivider(width: 1, color: c.divider),
          Expanded(
            flex: 3,
            child: _arriving(
              IndexedStack(
                index: [_libraryTab, _tagTab, _mixTab].indexOf(main),
                children: [_screen(_libraryTab), _screen(_tagTab), _screen(_mixTab)],
              ),
            ),
          ),
          if (showPlayer) ...[
            VerticalDivider(width: 1, color: c.divider),
            Expanded(flex: 2, child: _screen(_playerTab)),
          ],
        ],
      ),
    );
  }
}

/// Text-only tab bar: heading-font labels, the active one in accent with an
/// underline that grows in under it.
class _TabBar extends StatelessWidget {
  final List<String> tabs;
  final int selected;
  final ValueChanged<int> onSelected;

  const _TabBar({required this.tabs, required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    // Grows with larger text sizes rather than clipping the labels.
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return ColoredBox(
      color: c.bg,
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SizedBox(
              height: 62 * scale.clamp(1.0, 1.8),
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                role: SemanticsRole.tabBar,
                child: Row(
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      // Each tab takes a full quarter of the bar, so the whole
                      // strip is a tap target, not just the word.
                      Expanded(
                        child: _TabItem(
                          label: tabs[i],
                          selected: i == selected,
                          onTap: () => onSelected(i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A tab in the tab bar or rail. To VoiceOver: "Library, selected, tab".
/// [isTab] is false for the rail's Settings entry, which opens a page.
class _TabItem extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool isTab;

  const _TabItem({
    required this.label,
    required this.selected,
    required this.onTap,
    this.isTab = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final text = AnimatedDefaultTextStyle(
      duration: const Duration(milliseconds: 200),
      style: Organic.headingStyle(16, height: 1.2, color: selected ? c.accent700 : c.neutral700),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
    final mark = AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      height: 3,
      width: selected ? 26 : 0,
      decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(999)),
    );
    return Semantics(
      container: true,
      role: isTab ? SemanticsRole.tab : null,
      selected: isTab ? selected : null,
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [text, const SizedBox(height: 3), mark],
          ),
        ),
      ),
    );
  }
}

/// The tabs as a column down the left edge, for short and medium windows.
class _TabRail extends StatelessWidget {
  final List<String> tabs;
  final int selected;
  final ValueChanged<int> onSelected;
  final VoidCallback? onSettings;

  const _TabRail({
    required this.tabs,
    required this.selected,
    required this.onSelected,
    this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final scale = (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.8);
    Widget item(String label, bool isSelected, VoidCallback onTap, {bool isTab = true}) => SizedBox(
      height: 56 * scale,
      child: _TabItem(label: label, selected: isSelected, onTap: onTap, isTab: isTab),
    );
    return ColoredBox(
      color: c.bg,
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: 96 * scale,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              children: [
                Semantics(
                  container: true,
                  explicitChildNodes: true,
                  role: SemanticsRole.tabBar,
                  child: Column(
                    children: [
                      for (var i = 0; i < tabs.length; i++)
                        item(tabs[i], i == selected, () => onSelected(i)),
                    ],
                  ),
                ),
                if (onSettings != null) item('Settings', false, onSettings!, isTab: false),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wide windows' navigation: the app's name, the screens, and the song
/// playing at the bottom.
class _Sidebar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelected;
  final VoidCallback onSettings;
  final VoidCallback onOpenPlayer;
  final bool playerShown;

  const _Sidebar({
    required this.selected,
    required this.onSelected,
    required this.onSettings,
    required this.onOpenPlayer,
    required this.playerShown,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final queuePlayer = context.watch<QueuePlayer>();
    final song = queuePlayer.currentSong;

    Widget item(String label, IconData icon, bool isSelected, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: isSelected ? c.accent100 : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          container: true,
          selected: isSelected,
          button: true,
          label: label,
          onTap: onTap,
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(icon, size: 22, color: isSelected ? c.accent700 : c.neutral700),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      style: Organic.headingStyle(17, color: isSelected ? c.accent700 : c.text),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return ColoredBox(
      color: c.bg,
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: 240,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 18),
                  child: Semantics(
                    container: true,
                    header: true,
                    child: Text('Instant Playlist', style: Organic.headingStyle(22)),
                  ),
                ),
                item('Library', Icons.library_music_outlined, selected == 0, () => onSelected(0)),
                item('Tag', Icons.sell_outlined, selected == 2, () => onSelected(2)),
                item('Mix', Icons.tune_rounded, selected == 3, () => onSelected(3)),
                item('Settings', Icons.settings_outlined, false, onSettings),
                const Spacer(),
                if (song != null && !playerShown)
                  Semantics(
                    container: true,
                    button: true,
                    label: 'Open player: ${song.title}',
                    onTap: onOpenPlayer,
                    excludeSemantics: true,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: onOpenPlayer,
                        borderRadius: BorderRadius.circular(24),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: c.cardDecoration(radius: 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Organic.headingStyle(16, color: c.onCard),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Tap to open the Player',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: c.onCard.withValues(alpha: 0.75),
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
          ),
        ),
      ),
    );
  }
}

/// Library's side column in landscape: the playing song's disc, title,
/// seek bar and transport.
class _NowPlayingPanel extends StatelessWidget {
  final QueuePlayer queuePlayer;
  final VoidCallback onOpen;

  const _NowPlayingPanel({required this.queuePlayer, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final song = queuePlayer.currentSong!;
    return ColoredBox(
      color: c.surface,
      child: SafeArea(
        left: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                container: true,
                button: true,
                label: [
                  'Open player: ${song.title}',
                  if (song.artist != null) song.artist!,
                ].join(', '),
                onTap: onOpen,
                excludeSemantics: true,
                child: KeyboardFocus(
                  onActivate: onOpen,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpen,
                    child: Row(
                      children: [
                        PlayerDisc(
                          size: 74,
                          progress: queuePlayer.progressListenable,
                          spinning: queuePlayer.isPlaying,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Organic.headingStyle(18, height: 1.15),
                              ),
                              if (song.artist != null)
                                Text(
                                  song.artist!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 13, color: c.neutral700),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SeekBar(queuePlayer: queuePlayer),
              const SizedBox(height: 6),
              Center(child: PlaybackControls(queuePlayer: queuePlayer, compact: true)),
            ],
          ),
        ),
      ),
    );
  }
}
