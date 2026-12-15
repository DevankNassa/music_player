import 'package:flutter/widgets.dart';

/// Which of the app's four layouts fits the space the app is given. Picked
/// from the window size, not the device or orientation, so the same rules
/// cover iPhone, iPad, Split View, Slide Over and dual-screen devices.
enum ScreenLayout {
  /// Under 600 pt wide: iPhone portrait, iPad at a third in Split View or
  /// Slide Over, one screen of a dual-screen device. Today's layout, tabs
  /// along the bottom.
  narrow,

  /// Under 500 pt tall: iPhone in landscape. Tabs move to a rail on the
  /// left and each screen splits into two columns.
  short,

  /// 600–1000 pt wide: iPad portrait, iPad at a half or two thirds. Tab rail
  /// on the left, one wider column, the dock at the bottom.
  medium,

  /// Over 1000 pt wide: iPad landscape, a dual-screen device opened flat.
  /// A sidebar, then the open screen with the Player beside it.
  wide;

  static const narrowMaxWidth = 600.0;
  static const shortMaxHeight = 500.0;
  static const wideMinWidth = 1000.0;

  static ScreenLayout forSize(Size size) {
    if (size.height < shortMaxHeight && size.width > size.height) return short;
    if (size.width < narrowMaxWidth) return narrow;
    if (size.width < wideMinWidth) return medium;
    return wide;
  }

  static ScreenLayout of(BuildContext context) => forSize(MediaQuery.sizeOf(context));

  /// Short and medium put the tabs in a rail on the left.
  bool get hasRail => this == short || this == medium;
}

/// Whether a screen's own box is a landscape strip, e.g. the Player on an
/// iPhone turned sideways. Screens use their box rather than the window, so
/// a Player in the iPad's side pane still gets its portrait layout.
bool isLandscapeBox(BoxConstraints constraints) =>
    constraints.maxHeight < ScreenLayout.shortMaxHeight &&
    constraints.maxWidth > constraints.maxHeight * 1.2;
