import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/organic.dart';
import '../widgets/disc.dart';
import 'tag_service.dart';

/// The two strongest colours of a song's embedded cover art, for tinting
/// the Player's disc. Null when the file has no art or it can't be read.
///
/// Results are kept per file for the session, so going back to a song
/// doesn't read its art again.
class CoverColors {
  static final Map<String, Future<(Color, Color)?>> _cache = {};

  static Future<(Color, Color)?> of(String filePath) =>
      _cache.putIfAbsent(filePath, () => _read(filePath));

  /// Fits the raw art colours to the theme: soft enough for the grooves to
  /// sit behind the Player's text, with the label a deeper second colour.
  static DiscPalette palette((Color, Color) colors, OrganicColors c) {
    HSLColor tune(Color color, double lightness, double maxSaturation) {
      final hsl = HSLColor.fromColor(color);
      return hsl.withLightness(lightness).withSaturation(hsl.saturation.clamp(0.18, maxSaturation));
    }

    final (first, second) = colors;
    return DiscPalette(
      grooves: tune(first, c.isDark ? 0.34 : 0.66, 0.45).toColor(),
      label: tune(second, c.isDark ? 0.56 : 0.48, 0.65).toColor(),
    );
  }

  static Future<(Color, Color)?> _read(String filePath) async {
    try {
      final tag = await TagService.readRawTag(filePath);
      final pictures = tag?.pictures ?? const [];
      if (pictures.isEmpty) return null;
      final codec = await ui.instantiateImageCodec(pictures.first.bytes, targetWidth: 32);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      frame.image.dispose();
      codec.dispose();
      if (data == null) return null;
      return strongest(data.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

  /// Groups RGBA pixels into twelve hue bands, weighting each pixel by how
  /// colourful it is, and returns the averages of the two heaviest bands
  /// that aren't neighbours. Mostly grey art gives its average shade twice.
  static (Color, Color)? strongest(List<int> rgba) {
    const bands = 12;
    final weight = List<double>.filled(bands, 0);
    final sums = List.generate(bands, (_) => [0.0, 0.0, 0.0]);
    var greyR = 0.0, greyG = 0.0, greyB = 0.0, greyN = 0;

    for (var i = 0; i + 3 < rgba.length; i += 4) {
      if (rgba[i + 3] < 128) continue;
      final color = Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]);
      final hsl = HSLColor.fromColor(color);
      if (hsl.lightness < 0.12 || hsl.lightness > 0.9 || hsl.saturation < 0.18) {
        greyR += rgba[i];
        greyG += rgba[i + 1];
        greyB += rgba[i + 2];
        greyN++;
        continue;
      }
      final band = (hsl.hue / 360 * bands).floor() % bands;
      final w = hsl.saturation;
      weight[band] += w;
      sums[band][0] += rgba[i] * w;
      sums[band][1] += rgba[i + 1] * w;
      sums[band][2] += rgba[i + 2] * w;
    }

    Color average(int band) => Color.fromARGB(
      255,
      (sums[band][0] / weight[band]).round(),
      (sums[band][1] / weight[band]).round(),
      (sums[band][2] / weight[band]).round(),
    );

    final order = List.generate(bands, (i) => i)..sort((a, b) => weight[b].compareTo(weight[a]));
    if (weight[order.first] <= 0) {
      if (greyN == 0) return null;
      final grey = Color.fromARGB(255, greyR ~/ greyN, greyG ~/ greyN, greyB ~/ greyN);
      return (grey, grey);
    }
    final first = order.first;
    final second = order.skip(1).firstWhere((b) {
      final apart = (b - first).abs();
      return weight[b] > 0 && apart > 1 && apart < bands - 1;
    }, orElse: () => first);
    return (average(first), average(second));
  }
}
