// Reads and saves assessment components, marks and the grading scale
// (tables `components`, `marks`, `grade_scale`, SPEC §7).
// Used by the Marks tab in Course detail, the Add marks sheet and Grades.

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../models/component.dart';
import '../models/grade_row.dart';
import '../models/mark.dart';
import '../utils/constants.dart';

class MarksRepo {
  final Future<Database> Function() _openDb;

  MarksRepo({Future<Database> Function()? openDb})
    : _openDb = openDb ?? AppDatabase.instance;

  /// Returns a course's components in their saved order.
  Future<List<Component>> getComponents(int courseId) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'components',
      where: 'course_id = ?',
      whereArgs: [courseId],
      orderBy: 'sort, id',
    );
    return rows.map(Component.fromMap).toList();
  }

  /// Gives a course the IIUI split (Sessional 25 · Mid 25 · Final 50) when it
  /// has no components yet (SPEC §6.2). Does nothing if it already has some.
  Future<void> ensureDefaultComponents(int courseId) async {
    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      final List<Map<String, Object?>> existing = await txn.query(
        'components',
        columns: ['id'],
        where: 'course_id = ?',
        whereArgs: [courseId],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return;
      }
      int sort = 0;
      for (final DefaultComponent item in iiuiDefaultComponents) {
        await txn.insert('components', {
          'course_id': courseId,
          'name': item.name,
          'weight': item.weight,
          'planned_total': item.plannedTotal,
          'sort': sort,
        });
        sort = sort + 1;
      }
    });
  }

  /// Inserts a new component or updates an existing one. Returns its ID.
  Future<int> saveComponent(Component component) async {
    if (component.name.trim().isEmpty) {
      throw ArgumentError('A component needs a name.');
    }
    if (component.weight <= 0 || component.weight > 100) {
      throw ArgumentError('Weight must be more than 0 and at most 100.');
    }
    final double? plannedTotal = component.plannedTotal;
    if (plannedTotal != null && plannedTotal <= 0) {
      throw ArgumentError('Planned total must be more than 0.');
    }

    final Database db = await _openDb();
    final Map<String, Object?> values = component.toMap()..remove('id');
    final int? id = component.id;
    if (id == null) {
      return db.insert('components', values);
    }
    final int updated = await db.update(
      'components',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw StateError('The component no longer exists.');
    }
    return id;
  }

  /// Deletes a component and (through ON DELETE CASCADE) its marks.
  Future<void> deleteComponent(int id) async {
    final Database db = await _openDb();
    await db.delete('components', where: 'id = ?', whereArgs: [id]);
  }

  /// Returns every mark of a course, oldest first.
  Future<List<Mark>> getMarksForCourse(int courseId) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT marks.* FROM marks '
      'JOIN components ON components.id = marks.component_id '
      'WHERE components.course_id = ? '
      'ORDER BY marks.date, marks.id',
      [courseId],
    );
    return rows.map(Mark.fromMap).toList();
  }

  /// Inserts a new mark or updates an existing one. Returns its ID.
  Future<int> saveMark(Mark mark) async {
    if (mark.title.trim().isEmpty) {
      throw ArgumentError('A mark needs a title.');
    }
    if (mark.total <= 0) {
      throw ArgumentError('Total must be more than 0.');
    }
    if (mark.obtained < 0 || mark.obtained > mark.total) {
      throw ArgumentError('Obtained must be between 0 and the total.');
    }

    final Database db = await _openDb();
    final Map<String, Object?> values = mark.toMap()..remove('id');
    final int? id = mark.id;
    if (id == null) {
      return db.insert('marks', values);
    }
    final int updated = await db.update(
      'marks',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw StateError('The mark no longer exists.');
    }
    return id;
  }

  /// Deletes one mark.
  Future<void> deleteMark(int id) async {
    final Database db = await _openDb();
    await db.delete('marks', where: 'id = ?', whereArgs: [id]);
  }

  /// Returns the grading scale, highest minimum first (SPEC §6.3).
  Future<List<GradeRow>> getGradeScale() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'grade_scale',
      orderBy: 'min_percent DESC',
    );
    return rows.map(GradeRow.fromMap).toList();
  }
}
