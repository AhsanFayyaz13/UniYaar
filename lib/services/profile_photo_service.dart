// Profile photo (About you, setup wizard): picks an image with file_picker and
// copies it into the app's own folder on this phone. The photo is never sent
// anywhere; it is only shown on the phone (Today, More, Settings).

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

/// Photos bigger than this are refused, so the app stays fast.
const int maxProfilePhotoBytes = 10 * 1024 * 1024;

/// Saved photos are named `profile_photo_<time>.<ext>` in the app's folder.
const String profilePhotoPrefix = 'profile_photo_';

class ProfilePhotoService {
  const ProfilePhotoService();

  /// Lets the student choose a photo and saves a copy in the app's folder.
  /// Returns the saved file's path, or null when the student cancels.
  /// Throws a [FormatException] with a friendly message if the photo is too
  /// large.
  Future<String?> pickAndSavePhoto() async {
    final List<PlatformFile> files = await FilePicker.pickFiles(
      dialogTitle: 'Choose your photo',
      type: FileType.image,
    );
    if (files.isEmpty) {
      return null;
    }
    final PlatformFile file = files.first;
    final List<int> bytes = await file.readAsBytes();
    if (bytes.length > maxProfilePhotoBytes) {
      throw const FormatException(
        'This photo is too large. Choose one under 10 MB.',
      );
    }

    // A new name each time, so the screen doesn't show the old cached photo.
    String fileExtension = extension(file.name).toLowerCase();
    if (fileExtension.isEmpty) {
      fileExtension = '.jpg';
    }
    final String folder = await getDatabasesPath();
    final String fileName =
        '$profilePhotoPrefix${DateTime.now().millisecondsSinceEpoch}'
        '$fileExtension';
    final String path = join(folder, fileName);
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }

  /// Deletes older saved photos, keeping [keepPath] (empty keeps none).
  /// Called after the profile is saved. A failure here only leaves an
  /// unused file behind, so it is logged and ignored.
  Future<void> deleteOtherPhotos(String keepPath) async {
    try {
      final Directory folder = Directory(await getDatabasesPath());
      if (!folder.existsSync()) {
        return;
      }
      for (final FileSystemEntity entity in folder.listSync()) {
        final bool isPhoto = basename(entity.path)
            .startsWith(profilePhotoPrefix);
        if (entity is File && isPhoto && entity.path != keepPath) {
          await entity.delete();
        }
      }
    } catch (error) {
      // Not important enough to show the student.
      debugPrint('Could not delete old profile photos: $error');
    }
  }
}
