// Persist one active focus clock and commit elapsed minutes once (US-21).
import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../logic/study_stats.dart';

class FocusRepo {
  static const key = 'active_focus';
  Future<FocusRun?> current() async {
    final db = await AppDatabase.instance();
    final rows = await db.query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty
        ? null
        : FocusRun.decode(rows.single['value'] as String);
  }

  Future<void> save(FocusRun run) async {
    final db = await AppDatabase.instance();
    await db.insert('settings', {
      'key': key,
      'value': run.encode(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> finish(FocusRun run, DateTime now) async {
    final db = await AppDatabase.instance();
    await db.transaction((txn) async {
      final removed = await txn.delete(
        'settings',
        where: 'key = ? AND value = ?',
        whereArgs: [key, run.encode()],
      );
      if (removed == 0 || run.studied(now) == 0) return;
      await txn.insert('focus_sessions', {
        'course_id': run.courseId,
        'started_at': run.started.toIso8601String(),
        'planned_minutes': run.minutes,
        'actual_minutes': run.studied(now),
        'completed': run.left(now) == 0 ? 1 : 0,
      });
    });
  }

  Future<Map<int?, int>> totals() async {
    final db = await AppDatabase.instance();
    final rows = await db.rawQuery(
      'SELECT course_id, SUM(actual_minutes) AS minutes FROM focus_sessions GROUP BY course_id ORDER BY minutes DESC',
    );
    return {
      for (final row in rows) row['course_id'] as int?: row['minutes'] as int,
    };
  }
}
