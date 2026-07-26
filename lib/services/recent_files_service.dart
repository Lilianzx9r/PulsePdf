import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class RecentFile {
  final String id;
  final String path;
  final String name;
  final DateTime lastOpened;

  const RecentFile({
    required this.id,
    required this.path,
    required this.name,
    required this.lastOpened,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'name': name,
        'lastOpened': lastOpened.toIso8601String(),
      };

  factory RecentFile.fromJson(Map<String, dynamic> json) => RecentFile(
        id: json['id'] as String,
        path: json['path'] as String,
        name: json['name'] as String,
        lastOpened: DateTime.parse(json['lastOpened'] as String),
      );
}

class RecentFilesService {
  static const _key = 'recent_files';
  static const _maxFiles = 20;

  static Future<List<RecentFile>> getRecentFiles() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? [];
    return raw
        .map((e) => RecentFile.fromJson(jsonDecode(e) as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => b.lastOpened.compareTo(a.lastOpened));
  }

  static Future<void> addFile(RecentFile file) async {
    final prefs = await SharedPreferences.getInstance();
    final files = await getRecentFiles();

    // Remove duplicate
    files.removeWhere((f) => f.path == file.path);
    files.insert(0, file);

    // Keep only _maxFiles
    final trimmed = files.take(_maxFiles).toList();
    await prefs.setStringList(
      _key,
      trimmed.map((f) => jsonEncode(f.toJson())).toList(),
    );
  }

  static Future<void> removeFile(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final files = await getRecentFiles();
    files.removeWhere((f) => f.id == id);
    await prefs.setStringList(
      _key,
      files.map((f) => jsonEncode(f.toJson())).toList(),
    );
  }

  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
