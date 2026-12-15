import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:signature/signature.dart';

import '../theme/app_theme.dart';
import '../widgets/glass_widgets.dart';

class SignaturePadScreen extends StatefulWidget {
  final String pageImagePath;

  const SignaturePadScreen({
    super.key,
    required this.pageImagePath,
  });

  @override
  State<SignaturePadScreen> createState() => _SignaturePadScreenState();
}

class _SignaturePadScreenState extends State<SignaturePadScreen> {
  Color _penColor = Colors.black;
  late SignatureController _controller;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _controller = _createController(_penColor);
  }

  SignatureController _createController(Color color) {
    return SignatureController(
      penStrokeWidth: 4,
      penColor: color,
      exportBackgroundColor: Colors.transparent,
    );
  }

  void _changeColor(Color color) {
    final points = _controller.points;
    _controller.dispose();
    setState(() {
      _penColor = color;
      _controller = SignatureController(
        penStrokeWidth: 4,
        penColor: color,
        exportBackgroundColor: Colors.transparent,
        points: points,
      );
    });
  }

  Future<void> _applySignature() async {
    if (_controller.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan gambar tanda tangan terlebih dahulu.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final Uint8List? sigBytes = await _controller.toPngBytes();
      if (sigBytes == null) return;

      final docBytes = await File(widget.pageImagePath).readAsBytes();
      final docImg = img.decodeImage(docBytes);
      final sigImg = img.decodePng(sigBytes);

      if (docImg != null && sigImg != null) {
        final targetWidth = (docImg.width * 0.28).round().clamp(120, docImg.width ~/ 2);
        final resizedSig = img.copyResize(sigImg, width: targetWidth);

        final dstX = docImg.width - resizedSig.width - (docImg.width * 0.06).round();
        final dstY = docImg.height - resizedSig.height - (docImg.height * 0.06).round();

        img.compositeImage(
          docImg,
          resizedSig,
          dstX: dstX.clamp(0, docImg.width - 1),
          dstY: dstY.clamp(0, docImg.height - 1),
        );

        final outBytes = img.encodeJpg(docImg, quality: 92);
        await File(widget.pageImagePath).writeAsBytes(outBytes, flush: true);
      }

      if (mounted) {
        Navigator.pop(context, true);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AmbientGradientScaffold(
      gradient: AppTheme.detailBackground,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: Column(
          children: [
            Row(
              children: [
                GlassCircleButton(
                  icon: Icons.chevron_left_rounded,
                  onTap: () => Navigator.pop(context),
                ),
                const Expanded(
                  child: Text(
                    'Tanda Tangan Digital',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600, color: Colors.white),
                  ),
                ),
                GlassCircleButton(
                  icon: Icons.delete_outline_rounded,
                  tooltip: 'Bersihkan',
                  onTap: () => _controller.clear(),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Gambar tanda tangan Anda di area putih di bawah.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.white.withOpacity(0.8)),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _colorDot(Colors.black, 'Hitam'),
                const SizedBox(width: 12),
                _colorDot(const Color(0xFF0D47A1), 'Biru'),
                const SizedBox(width: 12),
                _colorDot(const Color(0xFFB71C1C), 'Merah'),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: GlassContainer(
                borderRadius: 26,
                opacity: 0.20,
                padding: const EdgeInsets.all(10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Signature(
                    controller: _controller,
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.coralPrimary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                ),
                onPressed: _isSaving ? null : _applySignature,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_rounded, color: Colors.white),
                label: const Text(
                  'Tempel Tanda Tangan',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _colorDot(Color color, String label) {
    final selected = _penColor == color;
    return GestureDetector(
      onTap: () => _changeColor(color),
      child: GlassContainer(
        borderRadius: 20,
        opacity: selected ? 0.85 : 0.16,
        tintColor: selected ? AppTheme.coralPrimary : Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            CircleAvatar(radius: 7, backgroundColor: color),
            const SizedBox(width: 7),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.white)),
          ],
        ),
      ),
    );
  }
}
