// Reads and saves assessment components, marks, the grading scale, previous
// semesters and actual grades (tables `components`, `marks`, `grade_scale`,
// `prev_semesters`, `courses.actual_grade`, SPEC §7).
// Used by the Marks tab, What do I need?, Grades and the grading scale editor.

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../models/component.dart';
import '../models/grade_row.dart';
import '../models/mark.dart';
import '../models/prev_semester.dart';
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

  /// Replaces the whole grading scale in one transaction (SPEC §6.3).
  Future<void> saveGradeScale(List<GradeRow> rows) async {
    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      await txn.delete('grade_scale');
      for (final GradeRow row in rows) {
        await txn.insert('grade_scale', {
          'letter': row.letter.trim(),
          'min_percent': row.minPercent,
          'points': row.points,
        });
      }
    });
  }

  /// Saves a course's actual grade, e.g. "B+", "W" or "I".
  /// Null clears it, so the course goes back to its projection.
  Future<void> setActualGrade(int courseId, String? grade) async {
    final Database db = await _openDb();
    await db.update(
      'courses',
      {'actual_grade': grade},
      where: 'id = ?',
      whereArgs: [courseId],
    );
  }

  /// Returns previous semesters (or transcript lines) in the order they were added.
  Future<List<PrevSemester>> getPrevSemesters() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'prev_semesters',
      orderBy: 'id',
    );
    return rows.map(PrevSemester.fromMap).toList();
  }

  /// Inserts or updates a previous semester. Returns its ID.
  Future<int> savePrevSemester(PrevSemester semester) async {
    if (semester.name.trim().isEmpty) {
      throw ArgumentError('A previous semester needs a name.');
    }
    if (semester.gpa < 0 || semester.gpa > 4) {
      throw ArgumentError('GPA must be from 0 to 4.');
    }
    if (semester.creditHours <= 0) {
      throw ArgumentError('Credit hours must be more than 0.');
    }

    final Database db = await _openDb();
    final Map<String, Object?> values = semester.toMap()..remove('id');
    final int? id = semester.id;
    if (id == null) {
      return db.insert('prev_semesters', values);
    }
    await db.update('prev_semesters', values, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  /// Deletes a previous semester.
  Future<void> deletePrevSemester(int id) async {
    final Database db = await _openDb();
    await db.delete('prev_semesters', where: 'id = ?', whereArgs: [id]);
  }
}
