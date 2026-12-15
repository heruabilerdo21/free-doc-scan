import 'package:flutter/material.dart';

import '../services/app_lock_service.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_widgets.dart';
import 'home_screen.dart';

class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  bool _checking = true;
  bool _unlocked = false;

  @override
  void initState() {
    super.initState();
    _initLock();
  }

  Future<void> _initLock() async {
    final enabled = await AppLockService.isLockEnabled();
    if (!enabled) {
      if (mounted) setState(() { _unlocked = true; _checking = false; });
      return;
    }
    if (mounted) setState(() => _checking = false);
    await _promptUnlock();
  }

  Future<void> _promptUnlock() async {
    final ok = await AppLockService.authenticate(
      reason: 'Verifikasi sidik jari / Face ID / PIN untuk membuka dokumen Anda',
    );
    if (ok && mounted) {
      setState(() => _unlocked = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const AmbientGradientScaffold(
        body: Center(child: CircularProgressIndicator(color: AppTheme.coralPrimary)),
      );
    }
    if (_unlocked) return const HomeScreen();

    return AmbientGradientScaffold(
      gradient: AppTheme.orbBackground,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: GlassContainer(
            borderRadius: 30,
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const GlassCircleButton(
                  icon: Icons.lock_rounded,
                  size: 64,
                  isActive: true,
                ),
                const SizedBox(height: 18),
                const Text(
                  'FreeDoc Scan Terkunci',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  'Lindungi dokumen KTP & file pribadi Anda dengan biometrik.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.white.withOpacity(0.78)),
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.coralPrimary,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  onPressed: _promptUnlock,
                  icon: const Icon(Icons.fingerprint_rounded),
                  label: const Text('Buka Kunci'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
