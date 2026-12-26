// Private course document copies. Android grants read access only to the selected file.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class LibraryFile {
  final String name, path;
  final int size;
  const LibraryFile(this.name, this.path, this.size);
}

class LibraryFiles {
  static const channel = MethodChannel('uniyaar/library');
  static const extensions = [
    'pdf',
    'doc',
    'docx',
    'ppt',
    'pptx',
    'xls',
    'xlsx',
    'txt',
    'png',
    'jpg',
    'jpeg',
    'webp',
  ];
  static Future<Directory> _directory() async {
    final base = Platform.isAndroid
        ? await channel.invokeMethod<String>('directory')
        : await getDatabasesPath();
    if (base == null) throw StateError('Storage unavailable');
    return Directory(p.join(base, 'course_materials'));
  }

  static Future<File> file(String name) async {
    if (!RegExp(r'^[0-9]+\.[a-z0-9]+$').hasMatch(name)) {
      throw const FormatException('Invalid library path.');
    }
    return File(p.join((await _directory()).path, name));
  }

  static Future<PlatformFile?> pick() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    return files.firstOrNull;
  }

  static Future<LibraryFile> copy(String name, Stream<List<int>> bytes) async {
    final ext = p.extension(name).toLowerCase();
    if (!extensions.contains(ext.replaceFirst('.', ''))) {
      throw const FormatException('Choose a document or image.');
    }
    final key = '${DateTime.now().microsecondsSinceEpoch}$ext';
    final target = await file(key);
    await target.parent.create(recursive: true);
    await target.create(exclusive: true);
    try {
      await bytes.pipe(target.openWrite());
      final size = await target.length();
      if (size == 0) throw const FormatException('This file is empty.');
      return LibraryFile(p.basename(name), key, size);
    } catch (_) {
      await target.delete();
      rethrow;
    }
  }

  static Future<void> open(String name) async {
    final saved = await file(name);
    if (!await saved.exists()) {
      throw const FormatException('The offline copy is missing.');
    }
    await channel.invokeMethod<void>('open', name);
  }

  static Future<void> remove(String name) async {
    final saved = await file(name);
    if (await saved.exists()) await saved.delete();
  }

  static Future<void> erase() async {
    final folder = await _directory();
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}
