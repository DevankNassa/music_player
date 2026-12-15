// Renders the iOS launch image from LaunchMark. Run on its own:
//   flutter test test/render_launch_image_test.dart --dart-define=RENDER_LAUNCH=true
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/theme/organic.dart';
import 'package:insta_playlist/widgets/launch_mark.dart';

const _render = bool.fromEnvironment('RENDER_LAUNCH');
const _dir = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';

void main() {
  testWidgets('renders the launch image', (tester) async {
    for (final font in [('Caprasimo', 'Caprasimo-Regular'), ('Figtree', 'Figtree-Regular')]) {
      final bytes = File('assets/fonts/${font.$2}.ttf').readAsBytesSync();
      await (FontLoader(font.$1)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
    for (final dark in [false, true]) {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: organicTheme(dark ? Brightness.dark : Brightness.light),
          home: Center(
            child: RepaintBoundary(key: key, child: const LaunchMark()),
          ),
        ),
      );
      // Lets the theme change finish animating.
      await tester.pumpAndSettle();
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      for (final scale in [1, 2, 3]) {
        final image = await tester.runAsync(() => boundary.toImage(pixelRatio: scale.toDouble()));
        final png = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
        final suffix = '${dark ? '-dark' : ''}${scale == 1 ? '' : '@${scale}x'}';
        File('$_dir/LaunchImage$suffix.png').writeAsBytesSync(png!.buffer.asUint8List());
      }
    }
  }, skip: !_render);
}
