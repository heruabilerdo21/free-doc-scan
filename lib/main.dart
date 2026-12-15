import 'package:flutter/material.dart';

import 'screens/app_lock_gate.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FreeDocScanApp());
}

class FreeDocScanApp extends StatelessWidget {
  const FreeDocScanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FreeDoc Scan',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildTheme(),
      home: const AppLockGate(),
    );
  }
}
