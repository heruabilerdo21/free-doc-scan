import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models/scanned_document.dart';

enum PdfCompressionPreset {
  hd('HD Asli', 92, 1800),
  medium('Sedang (<1MB)', 65, 1200),
  compact('Hemat (<300KB)', 40, 860);

  final String label;
  final int jpegQuality;
  final int maxDimension;
  const PdfCompressionPreset(this.label, this.jpegQuality, this.maxDimension);
}

class PdfExportService {
  static Future<Uint8List> buildPdfBytes(
    ScannedDocument doc, {
    PdfCompressionPreset preset = PdfCompressionPreset.hd,
  }) async {
    final pdf = pw.Document(
      title: doc.title,
      author: 'FreeDoc Scan',
    );

    for (final page in doc.pages) {
      final file = File(page.processedPath);
      if (!await file.exists()) continue;
      Uint8List bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);

      double imgW = 595.28;
      double imgH = 841.89;

      if (decoded != null) {
        img.Image working = decoded;
        if (preset != PdfCompressionPreset.hd) {
          final maxSide =
              decoded.width > decoded.height ? decoded.width : decoded.height;
          if (maxSide > preset.maxDimension) {
            working = img.copyResize(
              decoded,
              width: decoded.width >= decoded.height ? preset.maxDimension : null,
              height: decoded.height > decoded.width ? preset.maxDimension : null,
            );
          }
          bytes = Uint8List.fromList(
            img.encodeJpg(working, quality: preset.jpegQuality),
          );
        }
        imgW = working.width.toDouble();
        imgH = working.height.toDouble();
      }

      // Full-bleed page format matching exact image aspect ratio (no white margins!)
      final scale = 595.28 / (imgW > 0 ? imgW : 595.28);
      final pageFormat = PdfPageFormat(
        imgW * scale,
        imgH * scale,
        marginAll: 0,
      );

      final image = pw.MemoryImage(bytes);

      pdf.addPage(
        pw.Page(
          pageFormat: pageFormat,
          margin: pw.EdgeInsets.zero,
          build: (context) => pw.FullPage(
            ignoreMargins: true,
            child: pw.Image(image, fit: pw.BoxFit.fill),
          ),
        ),
      );
    }

    return pdf.save();
  }

  static Future<File> savePdfToTemp(
    ScannedDocument doc, {
    PdfCompressionPreset preset = PdfCompressionPreset.hd,
  }) async {
    final bytes = await buildPdfBytes(doc, preset: preset);
    final dir = await getTemporaryDirectory();
    final safeName = doc.title.replaceAll(RegExp(r'[^\w\s-]'), '_').trim();
    final fileName = '${safeName.isEmpty ? 'dokumen' : safeName}.pdf';
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static Future<void> sharePdf(
    ScannedDocument doc, {
    PdfCompressionPreset preset = PdfCompressionPreset.hd,
  }) async {
    final file = await savePdfToTemp(doc, preset: preset);
    await Share.shareXFiles(
      [XFile(file.path)],
      subject: doc.title,
      text: 'Dikirim dari FreeDoc Scan (Tanpa Watermark)',
    );
  }

  static Future<void> shareOcrAsWord(String title, String text) async {
    final dir = await getTemporaryDirectory();
    final safeName = title.replaceAll(RegExp(r'[^\w\s-]'), '_').trim();
    final safeHtml = text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('\n', '<br/>');
    final html =
        "<html xmlns:o='urn:schemas-microsoft-com:office:office' xmlns:w='urn:schemas-microsoft-com:office:word'><head><meta charset='utf-8'></head><body><h2>$title</h2><p>$safeHtml</p></body></html>";
    final file = File(p.join(dir.path, '${safeName.isEmpty ? 'ocr' : safeName}.doc'));
    await file.writeAsString(html, flush: true);
    await Share.shareXFiles([XFile(file.path)], subject: '$title (Word)');
  }

  static Future<void> shareImages(ScannedDocument doc) async {
    final files = doc.pages
        .where((page) => File(page.processedPath).existsSync())
        .map((page) => XFile(page.processedPath))
        .toList();
    if (files.isEmpty) return;
    await Share.shareXFiles(files, subject: doc.title);
  }

  static Future<void> previewAndPrintPdf(ScannedDocument doc) async {
    await Printing.layoutPdf(
      name: '${doc.title}.pdf',
      onLayout: (_) => buildPdfBytes(doc),
    );
  }
}
