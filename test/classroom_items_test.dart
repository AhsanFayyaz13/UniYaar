// Tests the Classroom tab rules (lib/logic/classroom_items.dart): coursework
// status words, attachments, and mapping materials and announcements.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/classroom_items.dart';
import 'package:uniyaar/models/classroom_item.dart';
import 'package:uniyaar/models/component.dart';
import 'package:uniyaar/models/classroom_post_data.dart';

ClassroomItem _work({
  String? state,
  bool late = false,
  double? grade,
  double? maxPoints,
  DateTime? due,
}) {
  return ClassroomItem(
    id: 'w',
    classroomCourseId: 'c',
    kind: 'work',
    title: 'Lab 3',
    state: state,
    late: late,
    grade: grade,
    maxPoints: maxPoints,
    dueAt: due?.toIso8601String(),
  );
}

void main() {
  final DateTime now = DateTime(2026, 12, 18, 12);

  test('Status words follow the submission state and due date', () {
    expect(
      classroomWorkStatusLabel(
        _work(state: 'RETURNED', grade: 18, maxPoints: 20),
        now,
      ),
      'Returned 18/20',
    );
    expect(
      classroomWorkStatusLabel(
        _work(state: 'RETURNED', grade: 17.5, maxPoints: 20),
        now,
      ),
      'Returned 17.5/20',
    );
    expect(classroomWorkStatusLabel(_work(state: 'RETURNED'), now), 'Returned');
    expect(
      classroomWorkStatusLabel(_work(state: 'TURNED_IN'), now),
      'Turned in',
    );
    expect(
      classroomWorkStatusLabel(_work(state: 'TURNED_IN', late: true), now),
      'Turned in late',
    );
    // Not turned in and the due date has passed.
    expect(
      classroomWorkStatusLabel(
        _work(state: 'CREATED', due: DateTime(2026, 12, 10)),
        now,
      ),
      'Missing',
    );
    // Taken back by the student, still due later.
    expect(
      classroomWorkStatusLabel(
        _work(state: 'RECLAIMED_BY_STUDENT', due: DateTime(2026, 12, 20)),
        now,
      ),
      'Assigned',
    );
    // No due date is never missing.
    expect(classroomWorkStatusLabel(_work(), now), 'Assigned');
  });

  test('Attachments are saved as title|url lines and read back', () {
    final String? saved = encodeAttachments(const [
      ClassroomAttachmentData(title: 'Week 3 | slides\n', url: 'https://a'),
      ClassroomAttachmentData(title: null, url: 'https://b'),
      ClassroomAttachmentData(title: 'No link', url: null),
    ]);
    expect(saved, 'Week 3 slides|https://a\nhttps://b|https://b');
    final List<ClassroomAttachment> read = decodeAttachments(saved);
    expect(read.map((ClassroomAttachment a) => a.title), [
      'Week 3 slides',
      'https://b',
    ]);
    expect(read.first.url, 'https://a');
    expect(encodeAttachments(const []), isNull);
    expect(decodeAttachments(null), isEmpty);
  });

  test('Materials keep their title; announcements use their first line', () {
    final List<ClassroomItem> items = mapClassroomPosts(
      classroomCourseId: 'c',
      kind: 'announcement',
      posts: [
        const ClassroomPostData(
          id: 'a1',
          text: 'Quiz on Monday.\nBring calculators.',
          creationTime: '2026-12-15T04:00:00Z',
          alternateLink: 'https://classroom.google.com/a1',
        ),
        ClassroomPostData(id: 'a2', text: 'x' * 100),
        const ClassroomPostData(id: 'a3', text: '   '),
        const ClassroomPostData(id: null, text: 'No id'),
      ],
    );
    expect(items, hasLength(2));
    expect(items.first.title, 'Quiz on Monday.');
    expect(items.first.description, 'Quiz on Monday.\nBring calculators.');
    expect(items.first.kind, 'announcement');
    expect(
      items.first.postedAt,
      DateTime.utc(2026, 12, 15, 4).toLocal().toIso8601String(),
    );
    expect(items.last.title.length, 80);
    expect(items.last.title, endsWith('…'));

    final List<ClassroomItem> materials = mapClassroomPosts(
      classroomCourseId: 'c',
      kind: 'material',
      posts: const [
        ClassroomPostData(
          id: 'm1',
          title: ' Lecture 5 slides ',
          attachments: [
            ClassroomAttachmentData(title: 'L5.pdf', url: 'https://drive/l5'),
          ],
        ),
      ],
    );
    expect(materials.single.title, 'Lecture 5 slides');
    expect(materials.single.description, isNull);
    expect(materials.single.attachments, 'L5.pdf|https://drive/l5');
  });

  test('Points drop a needless .0', () {
    expect(formatPoints(18), '18');
    expect(formatPoints(17.5), '17.5');
  });

  test('Spots announcements that cancel a class (US-17)', () {
    expect(
      mentionsCancellation("Today's lecture is CANCELLED due to rain"),
      isTrue,
    );
    expect(mentionsCancellation('Class postponed to Thursday'), isTrue);
    expect(mentionsCancellation('No class tomorrow'), isTrue);
    expect(mentionsCancellation('The class is off today'), isTrue);
    expect(mentionsCancellation('Office hours on Friday'), isFalse);
    expect(mentionsCancellation('Quiz 2 on Monday'), isFalse);
  });

  test('Suggests the Marks component for a returned grade (US-18)', () {
    const List<Component> components = [
      Component(id: 1, courseId: 1, name: 'Quizzes', weight: 10),
      Component(id: 2, courseId: 1, name: 'Assignments', weight: 15),
      Component(id: 3, courseId: 1, name: 'Final', weight: 50),
    ];
    const ClassroomItem quiz = ClassroomItem(
      id: 'q',
      classroomCourseId: 'c',
      kind: 'work',
      title: 'Quiz 2',
    );
    const ClassroomItem lab = ClassroomItem(
      id: 'l',
      classroomCourseId: 'c',
      kind: 'work',
      title: 'Lab 3',
    );
    expect(suggestedComponentId(quiz, components), 1);
    expect(suggestedComponentId(lab, components), 2);
    expect(suggestedComponentId(lab, const []), isNull);
  });
}
