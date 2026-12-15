import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:signature/signature.dart';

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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tanda Tangan Digital'),
        actions: [
          IconButton(
            tooltip: 'Bersihkan',
            onPressed: () => _controller.clear(),
            icon: const Icon(Icons.delete_outline),
          ),
          TextButton(
            onPressed: _isSaving ? null : _applySignature,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Tempel'),
          ),
        ],
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Gambar tanda tangan Anda di area putih di bawah. Tanda tangan akan ditempelkan di sudut kanan bawah halaman.',
              textAlign: TextAlign.center,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _colorDot(Colors.black, 'Hitam'),
              const SizedBox(width: 16),
              _colorDot(const Color(0xFF0D47A1), 'Biru'),
              const SizedBox(width: 16),
              _colorDot(const Color(0xFFB71C1C), 'Merah'),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade300, width: 2),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Signature(
                  controller: _controller,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _colorDot(Color color, String label) {
    final selected = _penColor == color;
    return InkWell(
      onTap: () => _changeColor(color),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? Theme.of(context).colorScheme.primary : Colors.grey.shade400,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(radius: 8, backgroundColor: color),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
