import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class AppUpdateInfo {
  final String latestVersion;
  final String currentVersion;
  final String apkDownloadUrl;
  final String releaseNotes;

  const AppUpdateInfo({
    required this.latestVersion,
    required this.currentVersion,
    required this.apkDownloadUrl,
    required this.releaseNotes,
  });
}

class UpdateService {
  static const _latestReleaseUrl =
      'https://api.github.com/repos/heruabilerdo21/free-doc-scan/releases/latest';

  static Future<AppUpdateInfo?> checkForUpdate() async {
    if (!Platform.isAndroid) return null;
    try {
      final info = await PackageInfo.fromPlatform();
      final resp = await http
          .get(
            Uri.parse(_latestReleaseUrl),
            headers: {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 8));

      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final rawTag = (data['tag_name'] as String? ?? '').replaceFirst('v', '');
      if (rawTag.isEmpty) return null;

      if (!_isNewer(rawTag, info.version)) return null;

      final assets = (data['assets'] as List<dynamic>? ?? []);
      String? apkUrl;
      for (final a in assets) {
        final name = (a['name'] as String? ?? '').toLowerCase();
        if (name.endsWith('.apk')) {
          apkUrl = a['browser_download_url'] as String?;
          break;
        }
      }
      if (apkUrl == null) return null;

      return AppUpdateInfo(
        latestVersion: rawTag,
        currentVersion: info.version,
        apkDownloadUrl: apkUrl,
        releaseNotes: (data['body'] as String? ?? 'Perbaikan performa & fitur baru.').trim(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> downloadAndInstall(
    String apkUrl, {
    required void Function(double progress) onProgress,
  }) async {
    final req = http.Request('GET', Uri.parse(apkUrl));
    final streamed = await req.send();
    final total = streamed.contentLength ?? 0;

    final dir = await getTemporaryDirectory();
    final apkFile = File(p.join(dir.path, 'freedoc_scan_update.apk'));
    final sink = apkFile.openWrite();

    int received = 0;
    await for (final chunk in streamed.stream) {
      sink.add(chunk);
      received += chunk.length;
      if (total > 0) {
        onProgress((received / total).clamp(0.0, 1.0));
      }
    }
    await sink.close();
    await OpenFilex.open(apkFile.path);
  }

  static bool _isNewer(String latest, String current) {
    final l = latest.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final c = current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final len = l.length > c.length ? l.length : c.length;
    for (int i = 0; i < len; i++) {
      final lv = i < l.length ? l[i] : 0;
      final cv = i < c.length ? c[i] : 0;
      if (lv > cv) return true;
      if (lv < cv) return false;
    }
    return false;
  }
}
