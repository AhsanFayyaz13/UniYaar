// SQLite access for a single course's Library, ordered by pin and last edit.
import '../db/app_database.dart';
import '../models/course_material.dart';
import '../services/library_files.dart';

class LibraryRepo {
  Future<List<CourseMaterial>> list(int courseId) async {
    final db = await AppDatabase.instance();
    final rows = await db.query(
      'course_materials',
      where: 'course_id = ?',
      whereArgs: [courseId],
      orderBy: 'is_pinned DESC, updated_at DESC, id DESC',
    );
    return rows.map(CourseMaterial.fromMap).toList();
  }

  Future<void> save({
    required int courseId,
    required String title,
    required String category,
    required String content,
    required String semester,
    CourseMaterial? existing,
    LibraryFile? attachment,
  }) async {
    final now = DateTime.now().toIso8601String();
    final values = <String, Object?>{
      'title': title.trim(),
      'category': category,
      'semester': semester.trim(),
      'content': content.trim(),
      'updated_at': now,
    };
    try {
      final db = await AppDatabase.instance();
      if (existing == null) {
        await db.insert('course_materials', {
          ...values,
          'course_id': courseId,
          'created_at': now,
          'file_name': attachment?.name,
          'file_path': attachment?.path,
          'file_size': attachment?.size,
        });
      } else {
        final count = await db.update(
          'course_materials',
          values,
          where: 'id = ? AND course_id = ?',
          whereArgs: [existing.id, courseId],
        );
        if (count == 0) throw StateError('Material unavailable');
      }
    } catch (_) {
      if (attachment != null) await LibraryFiles.remove(attachment.path);
      rethrow;
    }
  }

  Future<void> pin(CourseMaterial item, bool pinned) async {
    final db = await AppDatabase.instance();
    await db.update(
      'course_materials',
      {'is_pinned': pinned ? 1 : 0},
      where: 'id = ? AND course_id = ?',
      whereArgs: [item.id, item.courseId],
    );
  }

  Future<void> remove(CourseMaterial item) async {
    final db = await AppDatabase.instance();
    await db.transaction((txn) async {
      final count = await txn.delete(
        'course_materials',
        where: 'id = ? AND course_id = ?',
        whereArgs: [item.id, item.courseId],
      );
      if (count > 0 && item.filePath != null) {
        await LibraryFiles.remove(item.filePath!);
      }
    });
  }
}
