// Tests pure mapping of Google Classroom course data.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/classroom_mapper.dart';
import 'package:uniyaar/models/classroom_course_data.dart';
import 'package:uniyaar/models/classroom_course_work_data.dart';
import 'package:uniyaar/models/classroom_item.dart';
import 'package:uniyaar/models/classroom_link.dart';
import 'package:uniyaar/models/classroom_submission_data.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/utils/constants.dart';

void main() {
  test('Maps active courses to unticked, unlinked rows of one account', () {
    final links = mapClassroomCourses(accountEmail: 'me@iiu.edu.pk', [
      const ClassroomCourseData(
        id: ' course-1 ',
        name: ' PDC ',
        section: ' Section A ',
      ),
      const ClassroomCourseData(id: 'course-2', name: 'MAD'),
    ]);

    expect(links, hasLength(2));
    expect(links.first.classroomCourseId, 'course-1');
    expect(links.first.classroomName, 'PDC');
    expect(links.first.classroomSection, 'Section A');
    expect(links.first.courseId, isNull);
    // New classes start unticked until the student chooses them.
    expect(links.first.ignored, isTrue);
    expect(links.first.accountEmail, 'me@iiu.edu.pk');
    expect(links.last.classroomSection, isNull);
  });

  test('Skips a course with no usable ID or name and keeps the rest', () {
    final links = mapClassroomCourses([
      const ClassroomCourseData(id: ' ', name: 'PDC'),
      const ClassroomCourseData(id: 'course-1', name: ''),
      const ClassroomCourseData(id: 'course-2', name: 'MAD'),
    ]);
    expect(links.length, 1);
    expect(links.single.classroomName, 'MAD');
  });

  test('Maps due time, kind, link and submitted status to a local task', () {
    final DateTime syncedAt = DateTime(2026, 12, 16, 9);
    final tasks = mapClassroomTasks(
      courseId: 7,
      courseWork: const [
        ClassroomCourseWorkData(
          id: 'work-1',
          title: 'Weekly quiz',
          workType: 'ASSIGNMENT',
          alternateLink: 'https://classroom.google.com/work-1',
          dueYear: 2026,
          dueMonth: 12,
          dueDay: 18,
          dueHour: 10,
          dueMinute: 30,
        ),
      ],
      submissions: const [
        ClassroomSubmissionData(courseWorkId: 'work-1', state: 'TURNED_IN'),
      ],
      now: syncedAt,
    );

    expect(tasks, hasLength(1));
    expect(tasks.single.courseId, 7);
    expect(tasks.single.kind, 'quiz');
    expect(tasks.single.source, sourceClassroom);
    expect(tasks.single.externalId, 'work-1');
    expect(tasks.single.link, 'https://classroom.google.com/work-1');
    expect(
      tasks.single.dueAt,
      DateTime.utc(2026, 12, 18, 10, 30).toLocal().toIso8601String(),
    );
    expect(tasks.single.done, isTrue);
    expect(tasks.single.doneAt, syncedAt.toIso8601String());
  });

  test('Uses local 23:59 without due time and skips work without a date', () {
    final tasks = mapClassroomTasks(
      courseId: 3,
      courseWork: const [
        ClassroomCourseWorkData(
          id: 'dated',
          title: 'Assignment',
          workType: 'ASSIGNMENT',
          alternateLink: null,
          dueYear: 2026,
          dueMonth: 12,
          dueDay: 20,
          dueHour: null,
          dueMinute: null,
        ),
        ClassroomCourseWorkData(
          id: 'no-date',
          title: 'No deadline',
          workType: 'ASSIGNMENT',
          alternateLink: null,
          dueYear: null,
          dueMonth: null,
          dueDay: null,
          dueHour: null,
          dueMinute: null,
        ),
      ],
      submissions: const [
        ClassroomSubmissionData(
          courseWorkId: 'dated',
          state: 'RECLAIMED_BY_STUDENT',
        ),
      ],
      now: DateTime(2026, 12, 16),
    );

    expect(tasks, hasLength(1));
    expect(tasks.single.title, 'Assignment');
    expect(tasks.single.kind, 'assignment');
    expect(
      tasks.single.dueAt,
      DateTime(2026, 12, 20, 23, 59).toIso8601String(),
    );
    expect(tasks.single.done, isFalse);
    expect(tasks.single.doneAt, isNull);
  });

  test('Matches a unique app course by name and avoids ambiguous matches', () {
    const ClassroomLink link = ClassroomLink(
      classroomCourseId: 'class-1',
      classroomName: 'Parallel and Distributed Computing',
    );
    const Course course = Course(
      id: 5,
      name: 'Parallel and Distributed Computing',
      shortName: 'PDC',
      creditHours: 3,
      color: 0,
    );

    expect(bestClassroomCourseMatch(link, [course]), 5);
    expect(
      bestClassroomCourseMatch(link, [
        course,
        const Course(
          id: 6,
          name: 'Parallel and Distributed Computing',
          shortName: 'PDC',
          creditHours: 3,
          color: 0,
        ),
      ]),
      isNull,
    );
  });

  test('Skips coursework with a due date but no ID', () {
    expect(
      mapClassroomTasks(
        courseId: 1,
        courseWork: const [
          ClassroomCourseWorkData(
            id: null,
            title: 'Missing ID',
            workType: null,
            alternateLink: null,
            dueYear: 2026,
            dueMonth: 12,
            dueDay: 20,
            dueHour: null,
            dueMinute: null,
          ),
        ],
        submissions: const [],
      ),
      isEmpty,
    );
  });

  test('Classroom-only work becomes a task with no course', () {
    final tasks = mapClassroomTasks(
      courseId: null,
      courseWork: const [
        ClassroomCourseWorkData(
          id: 'fyp-1',
          title: 'Proposal',
          workType: 'ASSIGNMENT',
          alternateLink: null,
          dueYear: 2026,
          dueMonth: 12,
          dueDay: 22,
          dueHour: null,
          dueMinute: null,
        ),
      ],
      submissions: const [],
    );
    expect(tasks.single.courseId, isNull);
    expect(tasks.single.externalId, 'fyp-1');
  });

  test('Maps all coursework to items with state, grade and no-due work', () {
    final List<ClassroomItem> items = mapClassroomWorkItems(
      classroomCourseId: 'class-1',
      courseWork: const [
        ClassroomCourseWorkData(
          id: 'lab-3',
          title: ' Lab 3 ',
          workType: 'ASSIGNMENT',
          alternateLink: 'https://classroom.google.com/lab-3',
          dueYear: 2026,
          dueMonth: 12,
          dueDay: 10,
          dueHour: null,
          dueMinute: null,
          description: '  Submit the PDF.  ',
          creationTime: '2026-12-01T05:00:00Z',
          maxPoints: 20,
        ),
        ClassroomCourseWorkData(
          id: 'reading',
          title: 'Reading notes',
          workType: 'ASSIGNMENT',
          alternateLink: null,
          dueYear: null,
          dueMonth: null,
          dueDay: null,
          dueHour: null,
          dueMinute: null,
        ),
        ClassroomCourseWorkData(
          id: '',
          title: 'No id',
          workType: null,
          alternateLink: null,
          dueYear: null,
          dueMonth: null,
          dueDay: null,
          dueHour: null,
          dueMinute: null,
        ),
      ],
      submissions: const [
        ClassroomSubmissionData(
          courseWorkId: 'lab-3',
          state: 'RETURNED',
          late: true,
          assignedGrade: 18,
        ),
      ],
    );

    expect(items, hasLength(2));
    final ClassroomItem lab = items.first;
    expect(lab.kind, 'work');
    expect(lab.title, 'Lab 3');
    expect(lab.description, 'Submit the PDF.');
    expect(lab.state, 'RETURNED');
    expect(lab.late, isTrue);
    expect(lab.grade, 18);
    expect(lab.maxPoints, 20);
    expect(lab.dueAt, DateTime(2026, 12, 10, 23, 59).toIso8601String());
    expect(
      lab.postedAt,
      DateTime.utc(2026, 12, 1, 5).toLocal().toIso8601String(),
    );
    // Work with no due date is kept (it only isn't a task).
    expect(items.last.dueAt, isNull);
    expect(items.last.state, isNull);
  });

  test('Reads and writes the list of connected accounts', () {
    expect(splitAccounts(' a@iiu.edu.pk, b@gmail.com,,a@iiu.edu.pk '), [
      'a@iiu.edu.pk',
      'b@gmail.com',
    ]);
    expect(splitAccounts(null), isEmpty);
    expect(
      joinAccounts(['a@iiu.edu.pk', 'b@gmail.com']),
      'a@iiu.edu.pk,b@gmail.com',
    );
  });

  test('Matches a Classroom name that contains the course code or name', () {
    const List<Course> courses = [
      Course(
        id: 1,
        name: 'Parallel and Distributed Computing',
        shortName: 'PDC',
        code: 'CS324',
        creditHours: 3,
        color: 0,
      ),
      Course(id: 2, name: 'Mobile App Development', creditHours: 3, color: 0),
    ];
    expect(
      bestClassroomCourseMatch(
        const ClassroomLink(
          classroomCourseId: 'c',
          classroomName: 'CS-324 Parallel Computing (Fall 26)',
        ),
        courses,
      ),
      1,
    );
    expect(
      bestClassroomCourseMatch(
        const ClassroomLink(
          classroomCourseId: 'c',
          classroomName: 'PDC Fall 2026',
        ),
        courses,
      ),
      1,
    );
    expect(
      bestClassroomCourseMatch(
        const ClassroomLink(classroomCourseId: 'c', classroomName: 'FYP F-23'),
        courses,
      ),
      isNull,
    );
  });
}
