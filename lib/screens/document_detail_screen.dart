import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:uuid/uuid.dart';

import '../models/scanned_document.dart';
import '../services/document_storage_service.dart';
import '../services/image_filter_service.dart';
import '../services/ocr_service.dart';
import '../services/pdf_export_service.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_widgets.dart';
import 'signature_pad_screen.dart';

class DocumentDetailScreen extends StatefulWidget {
  final ScannedDocument document;
  final DocumentStorageService storage;

  const DocumentDetailScreen({
    super.key,
    required this.document,
    required this.storage,
  });

  @override
  State<DocumentDetailScreen> createState() => _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends State<DocumentDetailScreen> {
  static const _uuid = Uuid();
  late ScannedDocument _doc;
  late PageController _pageController;
  int _currentIndex = 0;
  bool _isBusy = false;
  int _imageRefreshTick = 0;

  @override
  void initState() {
    super.initState();
    _doc = widget.document;
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  ScannedPage get _currentPage => _doc.pages[_currentIndex];

  Future<void> _saveDoc(ScannedDocument updated) async {
    final withTime = updated.copyWith(updatedAt: DateTime.now());
    await widget.storage.saveDocument(withTime);
    if (mounted) {
      setState(() {
        _doc = withTime;
        _imageRefreshTick++;
      });
    }
  }

  Future<void> _renameDocument() async {
    final ctrl = TextEditingController(text: _doc.title);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.plumDark,
        title: const Text('Ubah Nama Dokumen'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Nama dokumen'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      await _saveDoc(_doc.copyWith(title: newName));
    }
  }

  Future<void> _applyFilterToCurrent(ScanFilterType filter) async {
    setState(() => _isBusy = true);
    try {
      final page = _currentPage;
      final oldProc = page.processedPath;
      final outPath = await widget.storage.createOutputPath();
      await ImageFilterService.applyFilter(
        originalPath: page.originalPath,
        outputPath: outPath,
        filter: filter,
        rotationDegrees: page.rotationDegrees,
      );

      final updatedPages = List<ScannedPage>.from(_doc.pages);
      updatedPages[_currentIndex] = page.copyWith(
        filter: filter,
        processedPath: outPath,
      );
      await _saveDoc(_doc.copyWith(pages: updatedPages));
      if (oldProc != page.originalPath && oldProc != outPath) {
        final f = File(oldProc);
        if (await f.exists()) await f.delete();
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _rotateCurrentPage() async {
    setState(() => _isBusy = true);
    try {
      final page = _currentPage;
      final newRot = (page.rotationDegrees + 90) % 360;
      final outPath = await widget.storage.createOutputPath();
      await ImageFilterService.applyFilter(
        originalPath: page.originalPath,
        outputPath: outPath,
        filter: page.filter,
        rotationDegrees: newRot,
      );

      final updatedPages = List<ScannedPage>.from(_doc.pages);
      updatedPages[_currentIndex] = page.copyWith(
        rotationDegrees: newRot,
        processedPath: outPath,
      );
      await _saveDoc(_doc.copyWith(pages: updatedPages));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _runOcr() async {
    setState(() => _isBusy = true);
    try {
      final text = await OcrService.extractText(_currentPage.processedPath);
      final updatedPages = List<ScannedPage>.from(_doc.pages);
      updatedPages[_currentIndex] = _currentPage.copyWith(ocrText: text);
      await _saveDoc(_doc.copyWith(pages: updatedPages));

      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        backgroundColor: AppTheme.plumDark,
        isScrollControlled: true,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Hasil OCR (Gratis)',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.description_outlined),
                        tooltip: 'Export Word (.doc)',
                        onPressed: text.isEmpty
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                PdfExportService.shareOcrAsWord(_doc.title, text);
                              },
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy),
                        tooltip: 'Salin',
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: text));
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Teks disalin ke clipboard')),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: SingleChildScrollView(
                  child: SelectableText(
                    text.isEmpty ? 'Tidak ada teks yang terdeteksi.' : text,
                    style: const TextStyle(fontSize: 14, height: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _openSignaturePad() async {
    final applied = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SignaturePadScreen(pageImagePath: _currentPage.processedPath),
      ),
    );
    if (applied == true && mounted) {
      imageCache.clear();
      imageCache.clearLiveImages();
      setState(() => _imageRefreshTick++);
    }
  }

  Future<void> _addMorePages() async {
    try {
      final pictures = await CunningDocumentScanner.getPictures(
        noOfPages: 20,
        isGalleryImportAllowed: true,
      );
      if (pictures == null || pictures.isEmpty) return;

      setState(() => _isBusy = true);
      final newPages = <ScannedPage>[];
      for (final picPath in pictures) {
        final origPath = await widget.storage.copyToScansDir(picPath, prefix: 'orig');
        final procPath = await widget.storage.createOutputPath();
        await ImageFilterService.applyFilter(
          originalPath: origPath,
          outputPath: procPath,
          filter: ScanFilterType.magicColor,
        );
        newPages.add(
          ScannedPage(
            id: _uuid.v4(),
            originalPath: origPath,
            processedPath: procPath,
            filter: ScanFilterType.magicColor,
          ),
        );
      }

      await _saveDoc(_doc.copyWith(pages: [..._doc.pages, ...newPages]));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _cropCurrentPage() async {
    final page = _currentPage;
    final cropped = await ImageCropper().cropImage(
      sourcePath: page.originalPath,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Potong Dokumen',
          toolbarColor: AppTheme.plumDark,
          toolbarWidgetColor: Colors.white,
          activeControlsWidgetColor: AppTheme.coralPrimary,
          lockAspectRatio: false,
        ),
        IOSUiSettings(title: 'Potong Dokumen'),
      ],
    );
    if (cropped == null) return;

    setState(() => _isBusy = true);
    try {
      final newOrig = await widget.storage.copyToScansDir(cropped.path, prefix: 'crop');
      final newProc = await widget.storage.createOutputPath();
      await ImageFilterService.applyFilter(
        originalPath: newOrig,
        outputPath: newProc,
        filter: page.filter,
        rotationDegrees: 0,
      );
      final updatedPages = List<ScannedPage>.from(_doc.pages);
      updatedPages[_currentIndex] = page.copyWith(
        originalPath: newOrig,
        processedPath: newProc,
        rotationDegrees: 0,
      );
      await _saveDoc(_doc.copyWith(pages: updatedPages));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _deleteCurrentPage() async {
    if (_doc.pages.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Minimal harus ada 1 halaman.')),
      );
      return;
    }
    final updatedPages = List<ScannedPage>.from(_doc.pages)..removeAt(_currentIndex);
    final nextIdx =
        _currentIndex >= updatedPages.length ? updatedPages.length - 1 : _currentIndex;
    await _saveDoc(_doc.copyWith(pages: updatedPages));
    if (mounted) setState(() => _currentIndex = nextIdx);
  }

  void _showExportMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.plumDark,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(
                'Ekspor & Kompres (Tanpa Watermark)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf, color: AppTheme.coralPrimary),
              title: const Text('Bagikan PDF — HD Asli'),
              onTap: () {
                Navigator.pop(ctx);
                PdfExportService.sharePdf(_doc, preset: PdfCompressionPreset.hd);
              },
            ),
            ListTile(
              leading: const Icon(Icons.compress_rounded, color: AppTheme.coralSoft),
              title: const Text('Kompres PDF — Sedang (<1MB)'),
              onTap: () {
                Navigator.pop(ctx);
                PdfExportService.sharePdf(_doc, preset: PdfCompressionPreset.medium);
              },
            ),
            ListTile(
              leading: const Icon(Icons.compress_rounded),
              title: const Text('Kompres PDF — Hemat (<300KB)'),
              onTap: () {
                Navigator.pop(ctx);
                PdfExportService.sharePdf(_doc, preset: PdfCompressionPreset.compact);
              },
            ),
            ListTile(
              leading: const Icon(Icons.print_rounded),
              title: const Text('Pratinjau & Cetak PDF'),
              onTap: () {
                Navigator.pop(ctx);
                PdfExportService.previewAndPrintPdf(_doc);
              },
            ),
            ListTile(
              leading: const Icon(Icons.image_rounded),
              title: const Text('Bagikan sebagai JPG'),
              onTap: () {
                Navigator.pop(ctx);
                PdfExportService.shareImages(_doc);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AmbientGradientScaffold(
      gradient: AppTheme.detailBackground,
      body: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                child: Row(
                  children: [
                    GlassCircleButton(
                      icon: Icons.chevron_left_rounded,
                      onTap: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: _renameDocument,
                        child: Column(
                          children: [
                            Text(
                              _doc.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              'Hal ${_currentIndex + 1}/${_doc.pages.length} • ${_currentPage.filter.label}',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withOpacity(0.75),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GlassCircleButton(
                      icon: _doc.isStarred ? Icons.star_rounded : Icons.star_border_rounded,
                      size: 40,
                      tooltip: 'Favorit',
                      onTap: () => _saveDoc(_doc.copyWith(isStarred: !_doc.isStarred)),
                    ),
                    const SizedBox(width: 8),
                    GlassCircleButton(
                      icon: Icons.ios_share_rounded,
                      size: 40,
                      isActive: true,
                      onTap: _showExportMenu,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _doc.pages.length,
                  onPageChanged: (idx) => setState(() => _currentIndex = idx),
                  itemBuilder: (_, idx) {
                    final page = _doc.pages[idx];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: GlassContainer(
                        borderRadius: 22,
                        opacity: 0.14,
                        padding: const EdgeInsets.all(6),
                        child: InteractiveViewer(
                          minScale: 0.8,
                          maxScale: 4.0,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Image.file(
                              File(page.processedPath),
                              key: ValueKey('${page.processedPath}_$_imageRefreshTick'),
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  scrollDirection: Axis.horizontal,
                  itemCount: ScanFilterType.values.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final f = ScanFilterType.values[idx];
                    final selected = _currentPage.filter == f;
                    return GestureDetector(
                      onTap: () => _applyFilterToCurrent(f),
                      child: GlassContainer(
                        borderRadius: 20,
                        opacity: selected ? 0.85 : 0.16,
                        tintColor: selected ? AppTheme.coralPrimary : Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Center(
                          child: Text(
                            f.label,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                child: GlassContainer(
                  borderRadius: 28,
                  opacity: 0.18,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _actionItem(Icons.crop_rounded, 'Potong', _cropCurrentPage),
                      _actionItem(Icons.rotate_right_rounded, 'Putar', _rotateCurrentPage),
                      _actionItem(Icons.text_fields_rounded, 'OCR', _runOcr),
                      _actionItem(Icons.draw_rounded, 'TTD', _openSignaturePad),
                      _actionItem(Icons.add_a_photo_rounded, 'Tambah', _addMorePages),
                      _actionItem(Icons.delete_outline_rounded, 'Hapus', _deleteCurrentPage),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_isBusy)
            Container(
              color: Colors.black45,
              child: const Center(
                child: CircularProgressIndicator(color: AppTheme.coralPrimary),
              ),
            ),
        ],
      ),
    );
  }

  Widget _actionItem(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: _isBusy ? null : onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 22),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Colors.white),
          ),
        ],
      ),
    );
  }
}
