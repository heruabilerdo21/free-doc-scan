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
    // 1. Subtle illumination leveling (25% blend) so shadows lift without washing out faces/IDs
    final smallW = (src.width / 24).round().clamp(16, 100);
    final smallH = (src.height / 24).round().clamp(16, 100);
    final bgSmall = img.copyResize(src, width: smallW, height: smallH);
    final bgFull = img.copyResize(
      bgSmall,
      width: src.width,
      height: src.height,
      interpolation: img.Interpolation.linear,
    );

    final out = img.Image.from(src);
    final hist = List<int>.filled(256, 0);
    final totalPixels = out.width * out.height;

    for (int y = 0; y < out.height; y++) {
      for (int x = 0; x < out.width; x++) {
        final p = out.getPixel(x, y);
        final b = bgFull.getPixel(x, y);
        final br = b.r < 60 ? 60 : b.r;
        final bg = b.g < 60 ? 60 : b.g;
        final bb = b.b < 60 ? 60 : b.b;

        final nr = ((p.r / br) * 242).clamp(0, 255) * 0.25 + p.r * 0.75;
        final ng = ((p.g / bg) * 242).clamp(0, 255) * 0.25 + p.g * 0.75;
        final nb = ((p.b / bb) * 242).clamp(0, 255) * 0.25 + p.b * 0.75;

        p
          ..r = nr.clamp(0, 255)
          ..g = ng.clamp(0, 255)
          ..b = nb.clamp(0, 255);

        final lum = img.getLuminanceRgb(p.r, p.g, p.b).round().clamp(0, 255);
        hist[lum]++;
      }
    }

    // 2. Conservative Auto-Levels (1% black point, 98.5% white point — no blown highlights!)
    int lowCut = 0;
    int highCut = 255;
    int acc = 0;
    final lowTarget = (totalPixels * 0.01).round();
    final highTarget = (totalPixels * 0.985).round();
    for (int i = 0; i < 256; i++) {
      acc += hist[i];
      if (lowCut == 0 && acc >= lowTarget) lowCut = i;
      if (acc >= highTarget) {
        highCut = i;
        break;
      }
    }
    final range = (highCut - lowCut).clamp(40, 255);

    for (final p in out) {
      p
        ..r = (((p.r - lowCut) / range) * 255).clamp(0, 255)
        ..g = (((p.g - lowCut) / range) * 255).clamp(0, 255)
        ..b = (((p.b - lowCut) / range) * 255).clamp(0, 255);
    }

    // 3. Clean contrast & rich color without harsh haloing
    return img.adjustColor(
      out,
      contrast: 1.14,
      saturation: 1.10,
      brightness: 1.02,
    );
  }

  static img.Image _removeShadows(img.Image src) {
    final smallW = (src.width / 24).round().clamp(16, 120);
    final smallH = (src.height / 24).round().clamp(16, 120);
    final bgSmall = img.copyResize(src, width: smallW, height: smallH);
    final bgFull = img.copyResize(
      bgSmall,
      width: src.width,
      height: src.height,
      interpolation: img.Interpolation.linear,
    );

    final out = img.Image.from(src);
    for (int y = 0; y < out.height; y++) {
      for (int x = 0; x < out.width; x++) {
        final p = out.getPixel(x, y);
        final b = bgFull.getPixel(x, y);
        final br = b.r < 40 ? 40 : b.r;
        final bg = b.g < 40 ? 40 : b.g;
        final bb = b.b < 40 ? 40 : b.b;
        p
          ..r = ((p.r / br) * 242).clamp(0, 255)
          ..g = ((p.g / bg) * 242).clamp(0, 255)
          ..b = ((p.b / bb) * 242).clamp(0, 255);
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
