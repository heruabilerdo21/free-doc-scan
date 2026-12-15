import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/scanned_document.dart';

class DocumentStorageService {
  static const _storageKey = 'freedocscan_documents_v1';
  static const _uuid = Uuid();

  Future<Directory> get _scansDir async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDir.path, 'scans'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<List<ScannedDocument>> loadDocuments() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];

    final decoded = jsonDecode(raw) as List<dynamic>;
    final docs = decoded
        .map((e) => ScannedDocument.fromJson(e as Map<String, dynamic>))
        .toList();
    docs.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return docs;
  }

  Future<void> _saveAll(List<ScannedDocument> docs) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(docs.map((d) => d.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }

  Future<void> saveDocument(ScannedDocument doc) async {
    final docs = await loadDocuments();
    final idx = docs.indexWhere((d) => d.id == doc.id);
    if (idx >= 0) {
      docs[idx] = doc;
    } else {
      docs.insert(0, doc);
    }
    await _saveAll(docs);
  }

  Future<void> deleteDocument(String docId) async {
    final docs = await loadDocuments();
    final target = docs.where((d) => d.id == docId).toList();
    for (final doc in target) {
      for (final page in doc.pages) {
        await _deleteIfExists(page.originalPath);
        await _deleteIfExists(page.processedPath);
      }
    }
    docs.removeWhere((d) => d.id == docId);
    await _saveAll(docs);
  }

  Future<String> copyToScansDir(String sourcePath, {String prefix = 'page'}) async {
    final dir = await _scansDir;
    final ext = p.extension(sourcePath).isEmpty ? '.jpg' : p.extension(sourcePath);
    final destPath = p.join(dir.path, '${prefix}_${_uuid.v4()}$ext');
    await File(sourcePath).copy(destPath);
    return destPath;
  }

  Future<String> createOutputPath({String prefix = 'proc', String ext = '.jpg'}) async {
    final dir = await _scansDir;
    return p.join(dir.path, '${prefix}_${_uuid.v4()}$ext');
  }

  Future<void> _deleteIfExists(String path) async {
    final f = File(path);
    if (await f.exists()) {
      await f.delete();
    }
  }
}
