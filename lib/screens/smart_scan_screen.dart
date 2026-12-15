import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/glass_widgets.dart';

class SmartScanScreen extends StatelessWidget {
  final VoidCallback onStartCameraScan;
  final VoidCallback onImportGallery;

  const SmartScanScreen({
    super.key,
    required this.onStartCameraScan,
    required this.onImportGallery,
  });

  @override
  Widget build(BuildContext context) {
    return AmbientGradientScaffold(
      gradient: AppTheme.orbBackground,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GlassCircleButton(
                  icon: Icons.close_rounded,
                  onTap: () => Navigator.pop(context),
                ),
                const Text(
                  'Smart Scanner',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                GlassCircleButton(
                  icon: Icons.tune_rounded,
                  onTap: onStartCameraScan,
                ),
              ],
            ),
            const Spacer(),
            OrganicScanOrb(
              size: 196,
              onTap: onStartCameraScan,
            ),
            const SizedBox(height: 44),
            Text(
              'Siap Memindai...',
              style: TextStyle(
                fontSize: 14,
                color: Colors.white.withOpacity(0.75),
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 12),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                'Ketuk orb atau tombol kamera untuk deteksi tepi, OCR gratis & PDF tanpa watermark.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ),
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                GlassCircleButton(
                  icon: Icons.photo_library_outlined,
                  size: 48,
                  tooltip: 'Impor Galeri',
                  onTap: () {
                    Navigator.pop(context);
                    onImportGallery();
                  },
                ),
                const SizedBox(width: 24),
                GlassCircleButton(
                  icon: Icons.document_scanner_rounded,
                  size: 68,
                  isActive: true,
                  tooltip: 'Mulai Scan Kamera',
                  onTap: () {
                    Navigator.pop(context);
                    onStartCameraScan();
                  },
                ),
                const SizedBox(width: 24),
                GlassCircleButton(
                  icon: Icons.more_vert_rounded,
                  size: 48,
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
