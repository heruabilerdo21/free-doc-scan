import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../models/scanned_document.dart';
import '../services/app_lock_service.dart';
import '../services/document_storage_service.dart';
import '../services/image_filter_service.dart';
import '../services/ocr_service.dart';
import '../services/pdf_export_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_widgets.dart';
import 'document_detail_screen.dart';
import 'smart_scan_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _uuid = Uuid();
  static const _folders = ['Semua', 'Kantor', 'KTP / ID', 'Pribadi', 'Favorit'];

  final _storage = DocumentStorageService();
  final _picker = ImagePicker();

  List<ScannedDocument> _docs = [];
  String _activeFolder = 'Semua';
  String _searchQuery = '';
  bool _isLoading = true;
  bool _isProcessingScan = false;
  bool _lockEnabled = false;
  bool _isGridView = false;

  @override
  void initState() {
    super.initState();
    _loadDocs();
    _loadLockState();
    _checkUpdatesSilently();
  }

  Future<void> _loadLockState() async {
    final enabled = await AppLockService.isLockEnabled();
    if (mounted) setState(() => _lockEnabled = enabled);
  }

  Future<void> _toggleAppLock() async {
    final canAuth = await AppLockService.canAuthenticate();
    if (!canAuth) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Perangkat tidak mendukung kunci biometrik / PIN.')),
        );
      }
      return;
    }
    final ok = await AppLockService.authenticate(
      reason: _lockEnabled ? 'Matikan kunci aplikasi' : 'Aktifkan kunci aplikasi',
    );
    if (!ok) return;
    await AppLockService.setLockEnabled(!_lockEnabled);
    if (mounted) {
      setState(() => _lockEnabled = !_lockEnabled);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _lockEnabled
                ? 'Kunci Biometrik AKTIF (dokumen terlindungi)'
                : 'Kunci Biometrik dimatikan',
          ),
        ),
      );
    }
  }

  Future<void> _checkUpdatesSilently({bool manual = false}) async {
    final update = await UpdateService.checkForUpdate();
    if (!mounted) return;
    if (update == null) {
      if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aplikasi sudah versi terbaru!')),
        );
      }
      return;
    }
    _showUpdateDialog(update);
  }

  void _showUpdateDialog(AppUpdateInfo update) {
    double progress = 0;
    bool downloading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: AppTheme.plumDark,
          title: Text('Update v${update.latestVersion} Tersedia!'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Versi saat ini: v${update.currentVersion}\n\n${update.releaseNotes}',
                style: const TextStyle(fontSize: 13),
              ),
              if (downloading) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: progress > 0 ? progress : null,
                  color: AppTheme.coralPrimary,
                ),
                const SizedBox(height: 6),
                Text(
                  'Mengunduh APK... ${(progress * 100).round()}%',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ],
          ),
          actions: [
            if (!downloading)
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Nanti'),
              ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.coralPrimary),
              onPressed: downloading
                  ? null
                  : () async {
                      setDlgState(() => downloading = true);
                      try {
                        await UpdateService.downloadAndInstall(
                          update.apkDownloadUrl,
                          onProgress: (p) => setDlgState(() => progress = p),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Gagal mengunduh update: $e')),
                          );
                        }
                      }
                    },
              child: const Text('Update Sekarang'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _loadDocs() async {
    final loaded = await _storage.loadDocuments();
    if (mounted) {
      setState(() {
        _docs = loaded;
        _isLoading = false;
      });
    }
  }

  Future<void> _scanWithCamera() async {
    try {
      final pictures = await CunningDocumentScanner.getPictures(
        noOfPages: 30,
        isGalleryImportAllowed: true,
      );
      if (pictures == null || pictures.isEmpty) return;
      await _createDocumentFromPaths(pictures);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuka scanner: $e')),
        );
      }
    }
  }

  Future<void> _importFromGallery() async {
    try {
      final images = await _picker.pickMultiImage(imageQuality: 95);
      if (images.isEmpty) return;
      await _createDocumentFromPaths(images.map((e) => e.path).toList());
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengimpor gambar: $e')),
        );
      }
    }
  }

  Future<void> _createDocumentFromPaths(
    List<String> paths, {
    String? customTitle,
    String? folder,
  }) async {
    setState(() => _isProcessingScan = true);
    try {
      final pages = <ScannedPage>[];
      for (final path in paths) {
        final origPath = await _storage.copyToScansDir(path, prefix: 'orig');
        final procPath = await _storage.createOutputPath();
        await ImageFilterService.applyFilter(
          originalPath: origPath,
          outputPath: procPath,
          filter: ScanFilterType.magicColor,
        );
        pages.add(
          ScannedPage(
            id: _uuid.v4(),
            originalPath: origPath,
            processedPath: procPath,
            filter: ScanFilterType.magicColor,
          ),
        );
      }

      final now = DateTime.now();
      String autoTitle =
          customTitle ?? 'Scan ${DateFormat('dd MMM yyyy HH:mm').format(now)}';

      // Smart OCR Auto-Naming on first page
      if (customTitle == null && pages.isNotEmpty) {
        try {
          final extracted = await OcrService.extractText(pages.first.processedPath);
          if (extracted.isNotEmpty) {
            pages[0] = pages[0].copyWith(ocrText: extracted);
            final lines = extracted
                .split('\n')
                .map((l) => l.trim())
                .where((l) => l.length >= 4)
                .toList();
            if (lines.isNotEmpty) {
              final cleaned = lines.first
                  .replaceAll(RegExp(r'[^\w\s\-]'), '')
                  .trim();
              if (cleaned.length >= 3) {
                autoTitle = cleaned.length > 34
                    ? cleaned.substring(0, 34).trim()
                    : cleaned;
              }
            }
          }
        } catch (_) {}
      }

      final targetFolder = folder ??
          ((_activeFolder == 'Semua' || _activeFolder == 'Favorit')
              ? 'Kantor'
              : _activeFolder);

      final doc = ScannedDocument(
        id: _uuid.v4(),
        title: autoTitle,
        folder: targetFolder,
        createdAt: now,
        updatedAt: now,
        pages: pages,
      );

      await _storage.saveDocument(doc);
      await _loadDocs();

      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DocumentDetailScreen(document: doc, storage: _storage),
          ),
        );
        await _loadDocs();
      }
    } finally {
      if (mounted) setState(() => _isProcessingScan = false);
    }
  }

  Future<void> _openKtpComposer() async {
    String? frontPath;
    String? backPath;

    await showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.plumDark,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Mode Scan KTP / ID Card (1 Halaman A4)',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final pics = await CunningDocumentScanner.getPictures(
                            noOfPages: 1,
                            isGalleryImportAllowed: true,
                          );
                          if (pics != null && pics.isNotEmpty) {
                            setModalState(() => frontPath = pics.first);
                          }
                        },
                        icon: Icon(frontPath == null ? Icons.document_scanner : Icons.check_circle),
                        label: Text(frontPath == null ? 'Scan Depan' : 'Depan ✓'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'Dari Galeri',
                      onPressed: () async {
                        final picked = await _picker.pickImage(source: ImageSource.gallery);
                        if (picked != null) setModalState(() => frontPath = picked.path);
                      },
                      icon: const Icon(Icons.photo_library_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final pics = await CunningDocumentScanner.getPictures(
                            noOfPages: 1,
                            isGalleryImportAllowed: true,
                          );
                          if (pics != null && pics.isNotEmpty) {
                            setModalState(() => backPath = pics.first);
                          }
                        },
                        icon: Icon(backPath == null ? Icons.document_scanner : Icons.check_circle),
                        label: Text(backPath == null ? 'Scan Belakang' : 'Belakang ✓'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'Dari Galeri',
                      onPressed: () async {
                        final picked = await _picker.pickImage(source: ImageSource.gallery);
                        if (picked != null) setModalState(() => backPath = picked.path);
                      },
                      icon: const Icon(Icons.photo_library_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.coralPrimary),
                  onPressed: frontPath == null
                      ? null
                      : () async {
                          Navigator.pop(ctx);
                          setState(() => _isProcessingScan = true);
                          try {
                            final outPath = await _storage.createOutputPath(prefix: 'ktp_a4');
                            await ImageFilterService.composeIdCardA4(
                              frontPath: frontPath!,
                              backPath: backPath,
                              outputPath: outPath,
                            );
                            await _createDocumentFromPaths(
                              [outPath],
                              customTitle: 'KTP_A4_${DateFormat('ddMMyy').format(DateTime.now())}',
                              folder: 'KTP / ID',
                            );
                          } finally {
                            if (mounted) setState(() => _isProcessingScan = false);
                          }
                        },
                  child: const Text('Gabung ke 1 Halaman A4'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openMergeModal() async {
    if (_docs.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Minimal perlu 2 dokumen untuk digabung.')),
      );
      return;
    }

    final selectedIds = <String>{};
    await showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.plumDark,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Gabung Beberapa Dokumen (PDF)',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView(
                    shrinkWrap: true,
                    children: _docs.map((d) {
                      final checked = selectedIds.contains(d.id);
                      return CheckboxListTile(
                        value: checked,
                        activeColor: AppTheme.coralPrimary,
                        title: Text(d.title),
                        subtitle: Text('${d.pages.length} halaman'),
                        onChanged: (v) => setModalState(() {
                          if (v == true) {
                            selectedIds.add(d.id);
                          } else {
                            selectedIds.remove(d.id);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.coralPrimary),
                  onPressed: selectedIds.length < 2
                      ? null
                      : () async {
                          Navigator.pop(ctx);
                          final mergedPages = <ScannedPage>[];
                          for (final d in _docs.where((e) => selectedIds.contains(e.id))) {
                            mergedPages.addAll(d.pages);
                          }
                          final now = DateTime.now();
                          final mergedDoc = ScannedDocument(
                            id: _uuid.v4(),
                            title: 'Gabungan_${selectedIds.length}_Dokumen',
                            folder: 'Kantor',
                            createdAt: now,
                            updatedAt: now,
                            pages: mergedPages,
                          );
                          await _storage.saveDocument(mergedDoc);
                          await _loadDocs();
                        },
                  child: Text('Gabung (${selectedIds.length} Dokumen)'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _scanWithManualCamera() async {
    try {
      final photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 95,
      );
      if (photo == null) return;
      await _createDocumentFromPaths([photo.path]);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuka kamera manual: $e')),
        );
      }
    }
  }

  Future<void> _deleteDocument(ScannedDocument doc) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.plumDark,
        title: const Text('Hapus Dokumen?'),
        content: Text('Dokumen "${doc.title}" akan dihapus permanen.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.coralPrimary),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _storage.deleteDocument(doc.id);
      await _loadDocs();
    }
  }

  Future<void> _moveFolder(ScannedDocument doc) async {
    const choices = ['Kantor', 'KTP / ID', 'Pribadi'];
    final next = choices[(choices.indexOf(doc.folder) + 1) % choices.length];
    await _storage.saveDocument(doc.copyWith(folder: next, updatedAt: DateTime.now()));
    await _loadDocs();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dipindah ke folder: $next')),
      );
    }
  }

  void _openSmartScanOrb() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SmartScanScreen(
          onStartCameraScan: _scanWithCamera,
          onStartManualCamera: _scanWithManualCamera,
          onImportGallery: _importFromGallery,
        ),
      ),
    );
  }

  int get _totalPages => _docs.fold(0, (sum, d) => sum + d.pages.length);

  List<ScannedDocument> get _filteredDocs {
    return _docs.where((doc) {
      if (_activeFolder == 'Favorit' && !doc.isStarred) return false;
      if (_activeFolder != 'Semua' &&
          _activeFolder != 'Favorit' &&
          doc.folder != _activeFolder) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final inTitle = doc.title.toLowerCase().contains(q);
        final inOcr = doc.pages.any((p) => (p.ocrText ?? '').toLowerCase().contains(q));
        return inTitle || inOcr;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visibleDocs = _filteredDocs;

    return AmbientGradientScaffold(
      gradient: AppTheme.homeBackground,
      bottomOverlay: _buildFloatingNavBar(),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 108),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                const SizedBox(height: 14),
                GlassContainer(
                  borderRadius: 18,
                  opacity: 0.14,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: TextField(
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                    decoration: InputDecoration(
                      icon: Icon(Icons.search_rounded, color: Colors.white.withOpacity(0.7), size: 20),
                      hintText: 'Cari judul dokumen atau teks OCR...',
                      hintStyle: TextStyle(color: Colors.white.withOpacity(0.55)),
                      border: InputBorder.none,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _buildQuickStatPills(),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Spotlight',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                    GestureDetector(
                      onTap: _openKtpComposer,
                      child: Text(
                        'Mode KTP',
                        style: TextStyle(fontSize: 12.5, color: Colors.white.withOpacity(0.78)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildSpotlightCard(),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _folders.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, idx) {
                            final f = _folders[idx];
                            final selected = _activeFolder == f;
                            return GestureDetector(
                              onTap: () => setState(() => _activeFolder = f),
                              child: GlassContainer(
                                borderRadius: 20,
                                opacity: selected ? 0.9 : 0.15,
                                tintColor: selected ? AppTheme.coralPrimary : Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                child: Text(
                                  f,
                                  style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w500),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GlassCircleButton(
                      icon: _isGridView ? Icons.view_list_rounded : Icons.grid_view_rounded,
                      size: 36,
                      tooltip: _isGridView ? 'Tampilan Daftar' : 'Tampilan Grid',
                      onTap: () => setState(() => _isGridView = !_isGridView),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_isLoading)
                  const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
                else if (visibleDocs.isEmpty)
                  _buildEmptyGlassCard()
                else if (_isGridView)
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.78,
                    ),
                    itemCount: visibleDocs.length,
                    itemBuilder: (_, idx) => _buildDocumentGridCard(visibleDocs[idx]),
                  )
                else
                  ...visibleDocs.map(_buildDocumentCard),
              ],
            ),
          ),
          if (_isProcessingScan)
            Container(
              color: Colors.black54,
              child: const Center(
                child: GlassContainer(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: AppTheme.coralPrimary),
                      SizedBox(height: 14),
                      Text('Memproses dokumen...', style: TextStyle(color: Colors.white)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(colors: [AppTheme.coralPrimary, AppTheme.coralSoft]),
            border: Border.all(color: Colors.white.withOpacity(0.4), width: 1.5),
          ),
          child: const Icon(Icons.document_scanner_rounded, color: Colors.white, size: 20),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Semua Fitur Pro Gratis', style: TextStyle(fontSize: 11.5, color: Colors.white.withOpacity(0.75))),
            const Text('FreeDoc Scan', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white)),
          ],
        ),
        const Spacer(),
        GlassCircleButton(
          icon: _lockEnabled ? Icons.lock_rounded : Icons.lock_open_rounded,
          size: 40,
          isActive: _lockEnabled,
          tooltip: 'Kunci Biometrik',
          onTap: _toggleAppLock,
        ),
        const SizedBox(width: 8),
        GlassCircleButton(
          icon: Icons.system_update_rounded,
          size: 40,
          tooltip: 'Cek Update',
          onTap: () => _checkUpdatesSilently(manual: true),
        ),
        const SizedBox(width: 8),
        GlassCircleButton(
          icon: Icons.photo_library_outlined,
          size: 40,
          showBadge: true,
          tooltip: 'Impor Galeri',
          onTap: _importFromGallery,
        ),
      ],
    );
  }

  Widget _buildQuickStatPills() {
    final items = [
      (Icons.document_scanner_rounded, '${_docs.length}', 'Scan', _scanWithCamera),
      (Icons.credit_card_rounded, 'A4', 'KTP/ID', _openKtpComposer),
      (Icons.merge_type_rounded, '$_totalPages', 'Gabung', _openMergeModal),
      (Icons.text_fields_rounded, 'OCR', 'Teks', _openSmartScanOrb),
      (Icons.auto_fix_high_rounded, 'HD', 'Galeri', _importFromGallery),
    ];

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: items.map((item) {
        return GestureDetector(
          onTap: item.$4,
          child: Column(
            children: [
              GlassContainer(
                width: 58,
                height: 80,
                borderRadius: 29,
                opacity: 0.16,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withOpacity(0.18)),
                      child: Icon(item.$1, size: 17, color: Colors.white),
                    ),
                    const SizedBox(height: 7),
                    Text(item.$2, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(item.$3, style: TextStyle(fontSize: 11, color: Colors.white.withOpacity(0.78))),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSpotlightCard() {
    final progress = _docs.isEmpty ? 0.85 : (_docs.length / (_docs.length + 3)).clamp(0.4, 0.95);
    return GlassContainer(
      borderRadius: 30,
      opacity: 0.14,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
      child: Column(
        children: [
          Align(
            alignment: Alignment.topRight,
            child: GlassCircleButton(icon: Icons.north_east_rounded, size: 38, onTap: _openSmartScanOrb),
          ),
          ScanRingGauge(
            progress: progress,
            valueText: _docs.isEmpty ? '100%' : '${_docs.length}',
            label: _docs.isEmpty ? 'Pro Gratis' : 'Dokumen',
            size: 174,
          ),
          const SizedBox(height: 14),
          const Text('Scan Tanpa Batas', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white)),
          const SizedBox(height: 6),
          Text(
            'Auto crop, Mode KTP A4, Hapus Bayangan, OCR offline, TTD digital & Kompres PDF tanpa watermark.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, height: 1.45, color: Colors.white.withOpacity(0.78)),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyGlassCard() {
    return GlassContainer(
      borderRadius: 20,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(shape: BoxShape.circle, color: AppTheme.coralPrimary.withOpacity(0.25)),
            child: const Icon(Icons.add_a_photo_rounded, color: AppTheme.coralSoft),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Belum ada dokumen', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white)),
                SizedBox(height: 3),
                Text('Ketuk tombol + di bawah untuk mulai memindai.', style: TextStyle(fontSize: 12, color: Colors.white70)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentCard(ScannedDocument doc) {
    final thumbPath = doc.pages.isNotEmpty ? doc.pages.first.processedPath : null;
    final dateStr = DateFormat('dd MMM, HH:mm').format(doc.updatedAt);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => DocumentDetailScreen(document: doc, storage: _storage)),
          );
          await _loadDocs();
        },
        child: GlassContainer(
          borderRadius: 20,
          opacity: 0.13,
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 46,
                  height: 58,
                  child: thumbPath != null && File(thumbPath).existsSync()
                      ? Image.file(File(thumbPath), fit: BoxFit.cover)
                      : Container(color: Colors.white12, child: const Icon(Icons.description_outlined, color: Colors.white70)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doc.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text('${doc.folder} • ${doc.pages.length} hal • $dateStr', style: TextStyle(fontSize: 11.5, color: Colors.white.withOpacity(0.72))),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, color: Colors.white70, size: 20),
                color: AppTheme.plumDark,
                onSelected: (val) {
                  if (val == 'pdf') {
                    PdfExportService.sharePdf(doc);
                  } else if (val == 'folder') {
                    _moveFolder(doc);
                  } else if (val == 'delete') {
                    _deleteDocument(doc);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'pdf', child: Text('Bagikan PDF')),
                  PopupMenuItem(value: 'folder', child: Text('Pindah Folder')),
                  PopupMenuItem(value: 'delete', child: Text('Hapus Dokumen')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDocumentGridCard(ScannedDocument doc) {
    final thumbPath = doc.pages.isNotEmpty ? doc.pages.first.processedPath : null;
    return GestureDetector(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => DocumentDetailScreen(document: doc, storage: _storage)),
        );
        await _loadDocs();
      },
      onLongPress: () => _deleteDocument(doc),
      child: GlassContainer(
        borderRadius: 22,
        opacity: 0.14,
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: thumbPath != null && File(thumbPath).existsSync()
                        ? Image.file(File(thumbPath), fit: BoxFit.cover)
                        : Container(
                            color: Colors.white12,
                            child: const Icon(Icons.description_outlined, color: Colors.white70, size: 32),
                          ),
                  ),
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${doc.pages.length} hal',
                        style: const TextStyle(fontSize: 10, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              doc.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.white),
            ),
            const SizedBox(height: 2),
            Text(
              doc.folder,
              style: TextStyle(fontSize: 11, color: Colors.white.withOpacity(0.72)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingNavBar() {
    return GlassContainer(
      borderRadius: 34,
      opacity: 0.22,
      tintColor: const Color(0xFF1A0F1B),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassCircleButton(
            icon: Icons.wb_sunny_outlined,
            isActive: _activeFolder != 'Favorit',
            onTap: () => setState(() => _activeFolder = 'Semua'),
          ),
          const SizedBox(width: 10),
          GlassCircleButton(
            icon: Icons.document_scanner_rounded,
            onTap: _openSmartScanOrb,
          ),
          const SizedBox(width: 10),
          GlassCircleButton(
            icon: Icons.favorite_border_rounded,
            isActive: _activeFolder == 'Favorit',
            onTap: () => setState(() => _activeFolder = 'Favorit'),
          ),
          const SizedBox(width: 10),
          GlassCircleButton(
            icon: Icons.add_rounded,
            tooltip: 'Scan Dokumen',
            onTap: _scanWithCamera,
          ),
        ],
      ),
    );
  }
}
