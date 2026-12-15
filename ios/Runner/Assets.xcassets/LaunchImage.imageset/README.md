# Launch Screen Assets

A picture of `LaunchMark` (lib/widgets/launch_mark.dart): the disc and the
app's name, in the light and dark palettes. The app's first frame draws the
same widget in the same spot, so the launch hands over without a jump.

Regenerate after changing `LaunchMark` or the palettes:

    flutter test test/render_launch_image_test.dart --dart-define=RENDER_LAUNCH=true

The background is the `LaunchBackground` colour set next to this folder.
