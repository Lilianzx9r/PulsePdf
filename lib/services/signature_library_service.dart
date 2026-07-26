import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// A signature saved to the user's personal library, reusable across
/// any document without having to redraw it.
class SavedSignature {
  final String id;
  final String name;
  final String fileName; // relative to the signatures/ directory
  final DateTime createdAt;

  const SavedSignature({
    required this.id,
    required this.name,
    required this.fileName,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'fileName': fileName,
        'createdAt': createdAt.toIso8601String(),
      };

  factory SavedSignature.fromJson(Map<String, dynamic> json) => SavedSignature(
        id: json['id'] as String,
        name: json['name'] as String,
        fileName: json['fileName'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

/// Persists hand-drawn signatures (as PNG files) so the user can reuse the
/// same signature across multiple PDF documents without redrawing it each
/// time. Metadata (name, creation date, file reference) is kept in
/// SharedPreferences as a JSON list; the actual PNG bytes live as individual
/// files under the app's documents directory, in a `signatures/` subfolder.
class SignatureLibraryService {
  static const _prefsKey = 'signature_library_v1';
  static const _uuid = Uuid();

  static Future<Directory> _signaturesDir() async {
    final dir = await getApplicationDocumentsDirectory();
    final sigDir = Directory(p.join(dir.path, 'signatures'));
    if (!await sigDir.exists()) {
      await sigDir.create(recursive: true);
    }
    return sigDir;
  }

  /// Returns all saved signatures, most recent first.
  static Future<List<SavedSignature>> getAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? [];
    final list = raw
        .map((e) => SavedSignature.fromJson(
            jsonDecode(e) as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// Saves a new signature (PNG bytes) under [name] and returns its record.
  static Future<SavedSignature> save(String name, Uint8List pngBytes) async {
    final dir = await _signaturesDir();
    final id = _uuid.v4();
    final fileName = '$id.png';
    await File(p.join(dir.path, fileName)).writeAsBytes(pngBytes);

    final signature = SavedSignature(
      id: id,
      name: name.trim().isEmpty ? 'Signature' : name.trim(),
      fileName: fileName,
      createdAt: DateTime.now(),
    );

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? [];
    raw.add(jsonEncode(signature.toJson()));
    await prefs.setStringList(_prefsKey, raw);

    return signature;
  }

  /// Loads the PNG bytes for a saved signature.
  static Future<Uint8List> loadBytes(SavedSignature signature) async {
    final dir = await _signaturesDir();
    return File(p.join(dir.path, signature.fileName)).readAsBytes();
  }

  /// Renames a saved signature in place.
  static Future<void> rename(SavedSignature signature, String newName) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? [];
    final updated = raw.map((e) {
      final json = jsonDecode(e) as Map<String, dynamic>;
      if (json['id'] == signature.id) {
        json['name'] = newName.trim().isEmpty ? signature.name : newName.trim();
      }
      return jsonEncode(json);
    }).toList();
    await prefs.setStringList(_prefsKey, updated);
  }

  /// Deletes a saved signature (both its metadata entry and PNG file).
  static Future<void> delete(SavedSignature signature) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? [];
    final updated = raw.where((e) {
      final json = jsonDecode(e) as Map<String, dynamic>;
      return json['id'] != signature.id;
    }).toList();
    await prefs.setStringList(_prefsKey, updated);

    try {
      final dir = await _signaturesDir();
      final file = File(p.join(dir.path, signature.fileName));
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Non-fatal: the metadata entry is already gone either way.
    }
  }
}
