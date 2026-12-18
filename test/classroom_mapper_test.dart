// Tests pure mapping of Google Classroom course data.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/classroom_mapper.dart';
import 'package:uniyaar/models/classroom_course_data.dart';
import 'package:uniyaar/models/classroom_course_work_data.dart';
import 'package:uniyaar/models/classroom_link.dart';
import 'package:uniyaar/models/classroom_submission_data.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/utils/constants.dart';

void main() {
  test('Maps active courses to unlinked local rows', () {
    final links = mapClassroomCourses([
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
    expect(links.first.ignored, isFalse);
    expect(links.last.classroomSection, isNull);
  });

  test('Rejects a course with no usable ID or name', () {
    expect(
      () => mapClassroomCourses([
        const ClassroomCourseData(id: ' ', name: 'PDC'),
      ]),
      throwsFormatException,
    );
    expect(
      () => mapClassroomCourses([
        const ClassroomCourseData(id: 'course-1', name: ''),
      ]),
      throwsFormatException,
    );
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

  test('Requires IDs and titles for coursework that has a due date', () {
    expect(
      () => mapClassroomTasks(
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
      throwsFormatException,
    );
  });
}
