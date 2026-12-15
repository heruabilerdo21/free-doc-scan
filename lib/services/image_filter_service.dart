import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../models/scanned_document.dart';

class _FilterRequest {
  final String inputPath;
  final String outputPath;
  final ScanFilterType filter;
  final int rotationDegrees;

  const _FilterRequest({
    required this.inputPath,
    required this.outputPath,
    required this.filter,
    required this.rotationDegrees,
  });
}

class ImageFilterService {
  static Future<String> applyFilter({
    required String originalPath,
    required String outputPath,
    required ScanFilterType filter,
    int rotationDegrees = 0,
  }) async {
    final req = _FilterRequest(
      inputPath: originalPath,
      outputPath: outputPath,
      filter: filter,
      rotationDegrees: rotationDegrees,
    );
    return compute(_processImageIsolate, req);
  }

  static Future<String> _processImageIsolate(_FilterRequest req) async {
    final bytes = await File(req.inputPath).readAsBytes();
    img.Image? image = img.decodeImage(bytes);
    if (image == null) {
      await File(req.inputPath).copy(req.outputPath);
      return req.outputPath;
    }

    final normalizedRot = ((req.rotationDegrees % 360) + 360) % 360;
    if (normalizedRot != 0) {
      image = img.copyRotate(image, angle: normalizedRot);
    }

    switch (req.filter) {
      case ScanFilterType.original:
        break;
      case ScanFilterType.magicColor:
        image = _magicColorPro(image);
        break;
      case ScanFilterType.shadowClean:
        image = _removeShadows(image);
        image = img.adjustColor(image, contrast: 1.20, brightness: 1.05);
        break;
      case ScanFilterType.grayscale:
        image = img.grayscale(image);
        image = img.adjustColor(image, contrast: 1.25, brightness: 1.04);
        break;
      case ScanFilterType.bw:
        image = img.grayscale(image);
        image = img.adjustColor(image, contrast: 1.85, brightness: 1.10);
        image = _thresholdDocument(image, 145);
        break;
      case ScanFilterType.brighten:
        image = img.adjustColor(
          image,
          brightness: 1.18,
          contrast: 1.10,
        );
        break;
    }

    final encoded = Uint8List.fromList(img.encodeJpg(image, quality: 92));
    await File(req.outputPath).writeAsBytes(encoded, flush: true);
    return req.outputPath;
  }

  static img.Image _magicColorPro(img.Image src) {
    // Gentle luminance-only shadow lift (preserves all true hues & skin tones!)
    final out = _removeShadowsLuminance(src, strength: 0.40);
    return img.adjustColor(
      out,
      contrast: 1.15,
      saturation: 1.12,
      brightness: 1.03,
    );
  }

  static img.Image _removeShadows(img.Image src) {
    // Stronger luminance-only shadow removal (preserves colors, no weird gray blotches!)
    final out = _removeShadowsLuminance(src, strength: 0.85);
    return img.adjustColor(out, contrast: 1.12, brightness: 1.02);
  }

  /// Removes uneven lighting/shadows using a luminance-only local-max background
  /// map so colors (red headers, faces, stamps) stay 100% natural with zero halo.
  static img.Image _removeShadowsLuminance(
    img.Image src, {
    required double strength,
  }) {
    final smallW = (src.width / 20).round().clamp(24, 96);
    final smallH = (src.height / 20).round().clamp(24, 96);
    final small = img.copyResize(src, width: smallW, height: smallH);

    // 1. Compute grayscale luminance grid
    final lumGrid = List<double>.filled(smallW * smallH, 255.0);
    for (int y = 0; y < smallH; y++) {
      for (int x = 0; x < smallW; x++) {
        final p = small.getPixel(x, y);
        lumGrid[y * smallW + x] =
            (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).toDouble();
      }
    }

    // 2. Local-max (dilation, radius 2) to estimate paper illumination without dark text/faces
    final dilGrid = List<double>.filled(smallW * smallH, 255.0);
    for (int y = 0; y < smallH; y++) {
      for (int x = 0; x < smallW; x++) {
        double maxV = 0;
        for (int dy = -2; dy <= 2; dy++) {
          final ny = (y + dy).clamp(0, smallH - 1);
          for (int dx = -2; dx <= 2; dx++) {
            final nx = (x + dx).clamp(0, smallW - 1);
            final v = lumGrid[ny * smallW + nx];
            if (v > maxV) maxV = v;
          }
        }
        dilGrid[y * smallW + x] = maxV;
      }
    }

    // 3. Smooth box blur on illumination map
    final bgSmall = img.Image(width: smallW, height: smallH);
    for (int y = 0; y < smallH; y++) {
      for (int x = 0; x < smallW; x++) {
        double sum = 0;
        int count = 0;
        for (int dy = -2; dy <= 2; dy++) {
          final ny = (y + dy).clamp(0, smallH - 1);
          for (int dx = -2; dx <= 2; dx++) {
            final nx = (x + dx).clamp(0, smallW - 1);
            sum += dilGrid[ny * smallW + nx];
            count++;
          }
        }
        final v = (sum / count).round().clamp(80, 255);
        bgSmall.setPixelRgb(x, y, v, v, v);
      }
    }

    final bgFull = img.copyResize(
      bgSmall,
      width: src.width,
      height: src.height,
      interpolation: img.Interpolation.linear,
    );

    // 4. Scale R, G, B by the SAME scalar luminance gain (preserves exact colors!)
    final out = img.Image.from(src);
    for (int y = 0; y < out.height; y++) {
      for (int x = 0; x < out.width; x++) {
        final p = out.getPixel(x, y);
        final bgLum = bgFull.getPixel(x, y).r.toDouble().clamp(85.0, 255.0);
        final rawGain = (246.0 / bgLum).clamp(1.0, 2.0);
        final gain = 1.0 + (rawGain - 1.0) * strength;
        p
          ..r = (p.r * gain).clamp(0, 255)
          ..g = (p.g * gain).clamp(0, 255)
          ..b = (p.b * gain).clamp(0, 255);
      }
    }
    return out;
  }

  static Future<String> composeIdCardA4({
    required String frontPath,
    required String? backPath,
    required String outputPath,
  }) async {
    final canvas = img.Image(width: 1240, height: 1754);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));

    Future<void> placeCard(String path, int dstY) async {
      final bytes = await File(path).readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return;
      final resized = img.copyResize(decoded, width: 780, height: 492);
      img.compositeImage(canvas, resized, dstX: 230, dstY: dstY);
    }

    await placeCard(frontPath, 250);
    if (backPath != null) {
      await placeCard(backPath, 920);
    }

    final encoded = Uint8List.fromList(img.encodeJpg(canvas, quality: 92));
    await File(outputPath).writeAsBytes(encoded, flush: true);
    return outputPath;
  }

  static img.Image _thresholdDocument(img.Image src, int threshold) {
    final out = img.Image.from(src);
    for (final pixel in out) {
      final lum = img.getLuminanceRgb(pixel.r, pixel.g, pixel.b);
      final v = lum >= threshold ? 255 : 18;
      pixel
        ..r = v
        ..g = v
        ..b = v;
    }
    return out;
  }
}
