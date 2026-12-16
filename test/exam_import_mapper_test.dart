// Tests course matching and task fields derived from parsed exam rows.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/exam_import_mapper.dart';
import 'package:uniyaar/logic/exam_sheet_parser.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/models/task.dart';
import 'package:uniyaar/utils/constants.dart';

void main() {
  const Course pdc = Course(
    id: 8,
    name: 'Parallel and Distributed Computing',
    shortName: 'PDC',
    code: 'CS-363',
    creditHours: 3,
    color: 0xFF4F46E5,
  );

  test('Matches an exam by normalized course code', () {
    final ParsedExam exam = _exam(code: 'CS363');

    expect(matchExamCourse(exam, [pdc]), same(pdc));
  });

  test('Matches a no-code exam only when Dice similarity reaches 0.75', () {
    final ParsedExam typo = _exam(code: null, name: 'E-Comerce');
    final Course eCommerce = _course(name: 'E-Comerece');
    final Course unrelated = _course(name: 'Data Structures');

    expect(
      diceCoefficient('E-Comerce', 'E-Comerece'),
      greaterThanOrEqualTo(0.75),
    );
    expect(matchExamCourse(typo, [unrelated, eCommerce]), same(eCommerce));
    expect(matchExamCourse(typo, [unrelated]), isNull);
  });

  test('Builds a local imported exam task with a stable external ID', () {
    final Task task = importedExamTask(
      _exam(code: 'CS411', name: 'Compiler Construction', lab: true),
      kind: 'mid',
      course: _course(id: 9, name: 'Compiler Construction', code: 'CS411'),
    );

    expect(task.kind, 'mid');
    expect(task.title, 'Mid: Compiler Construction (Lab)');
    expect(task.courseId, 9);
    expect(task.dueAt, '2026-10-27T16:00:00');
    expect(task.endAt, '2026-10-27T17:30:00');
    expect(task.externalId, 'exam:mid:CS411:2026-10-27:16:00');
    expect(task.source, sourceImport);
    expect(task.remindDayBefore, isTrue);
    expect(task.remindTwoHours, isTrue);
  });
}

ParsedExam _exam({
  String? code = 'CS363',
  String name = 'Parallel and Distributed Computing',
  bool lab = false,
}) {
  return ParsedExam(
    date: '2026-10-27',
    start: '16:00',
    end: '17:30',
    code: code,
    name: name,
    lab: lab,
    teachers: null,
    batches: 'BSCS F23',
    room: null,
    row: 36,
  );
}

Course _course({int? id, required String name, String? code}) {
  return Course(
    id: id,
    name: name,
    code: code,
    creditHours: 3,
    color: 0xFF4F46E5,
  );
}
