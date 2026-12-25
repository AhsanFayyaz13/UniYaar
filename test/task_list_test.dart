// Tests local task filtering, ordering and date shortcuts on Tasks.

import 'package:flutter_test/flutter_test.dart';
import 'package:uniyaar/logic/task_list.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/models/task.dart';

void main() {
  final now = DateTime(2026, 12, 31, 23, 30);
  const mad = Course(
    id: 5,
    name: 'Mobile Application Development',
    shortName: 'MAD',
    code: 'CS322',
    creditHours: 3,
    color: 0xff123456,
  );
  const report = Task(
    id: 1,
    courseId: 5,
    title: 'Write report',
    kind: 'assignment',
    dueAt: '2026-12-31T23:59',
  );
  const lab = Task(
    id: 2,
    title: 'Build demo',
    kind: 'project',
    dueAt: '2027-01-01T09:00',
    externalId: 'work',
    source: 'classroom',
  );
  const work = [lab, report];

  test('Exams only keeps midterms and finals', () {
    const mid = Task(title: 'Mid', kind: 'mid', dueAt: '2027-01-02');
    const exam = Task(title: 'Final', kind: 'final', dueAt: '2027-01-04');
    expect(
      visibleTasks(
        [lab, mid, report, exam],
        courses: const {},
        classroomNames: const {},
        query: '',
        courseId: null,
        classroomOnly: false,
        examsOnly: true,
        sort: TaskSort.date,
        now: now,
      ),
      [mid, exam],
    );
  });

  test('Done uses completion dates and Course sorts by the displayed name', () {
    const done = [
      Task(
        kind: 'quiz',
        title: 'Older',
        courseId: 5,
        done: true,
        dueAt: '2026-12-31',
        doneAt: '2026-12-29',
      ),
      Task(
        kind: 'quiz',
        title: 'Newer',
        externalId: 'work',
        done: true,
        dueAt: '2026-12-28',
        doneAt: '2026-12-30',
      ),
    ];
    List<Task> sorted(TaskSort sort) => visibleTasks(
      done,
      courses: const {5: mad},
      classroomNames: const {'work': 'Networks'},
      query: '',
      courseId: null,
      classroomOnly: false,
      sort: sort,
      now: now,
    );
    expect(sorted(TaskSort.date).first.title, 'Newer');
    expect(sorted(TaskSort.course).first.title, 'Older');
  });

  test(
    'Search matches full course names, codes and Classroom-only classes',
    () {
      List<Task> search(
        String query, {
        bool classroomOnly = false,
        int? courseId,
      }) => visibleTasks(
        work,
        courses: const {5: mad},
        classroomNames: const {'work': 'FYP'},
        query: query,
        classroomOnly: classroomOnly,
        courseId: courseId,
        sort: TaskSort.date,
        now: now,
      );
      expect(search(' application '), [report]);
      expect(search('cs322'), [report]);
      expect(search('fyp'), [lab]);
      expect(search('demo', courseId: 5), isEmpty);
      expect(search('', classroomOnly: true), [lab]);
      expect(search(''), [report, lab]);
      expect(work.first, lab);
    },
  );

  test('Date groups respect local midnight and distinguish past exams', () {
    expect(taskGroup(report, now), 'Today');
    expect(taskGroup(lab, now), 'Tomorrow');
    expect(taskGroup(report, DateTime(2027, 1, 1)), 'Overdue');
    expect(
      taskGroup(
        const Task(kind: 'mid', title: 'MAD', dueAt: '2026-11-02T16:00'),
        now,
      ),
      'Past exams',
    );
    expect(
      taskGroup(const Task(kind: 'quiz', title: 'Quiz', dueAt: 'invalid'), now),
      'No date',
    );
  });

  test('Quick dates use local days across the end of the year', () {
    expect(quickDueDate(now, QuickDue.tonight), DateTime(2026, 12, 31, 23, 59));
    expect(quickDueDate(now, QuickDue.tomorrow), DateTime(2027, 1, 1, 9));
    expect(quickDueDate(now, QuickDue.nextWeek), DateTime(2027, 1, 7, 9));
  });
}
