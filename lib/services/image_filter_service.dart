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
        image = img.adjustColor(
          image,
          contrast: 1.28,
          brightness: 1.06,
          saturation: 1.18,
        );
        image = img.convolution(
          image,
          filter: [0, -1, 0, -1, 5, -1, 0, -1, 0],
          div: 1,
        );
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
