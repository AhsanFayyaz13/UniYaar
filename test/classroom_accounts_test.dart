// Tests Classroom with two Google accounts on a real SQLite database
// (sqflite_common_ffi) and a fake Google service: the version 1 → 2 upgrade,
// choosing this semester's courses, "Classroom only" work in Tasks, an
// account that needs reconnecting, coursework the teacher deleted, and
// disconnecting one account (SPEC §6.9, §7 v2).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:uniyaar/db/app_database.dart';
import 'package:uniyaar/logic/classroom_mapper.dart';
import 'package:uniyaar/models/classroom_course_data.dart';
import 'package:uniyaar/models/classroom_course_work_data.dart';
import 'package:uniyaar/models/classroom_item.dart';
import 'package:uniyaar/models/classroom_link.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/models/task.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/bus_route_repo.dart';
import 'package:uniyaar/repositories/classroom_repo.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/task_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/repositories/timetable_repo.dart';
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/classroom_service.dart';
import 'package:uniyaar/services/classroom_sync_coordinator.dart';
import 'package:uniyaar/services/notification_service.dart';
import 'package:uniyaar/utils/constants.dart';

const String uni = 'student@iiu.edu.pk';
const String gmail = 'student@gmail.com';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    final Directory folder = Directory.systemTemp.createTempSync('uniyaar_');
    await databaseFactory.setDatabasesPath(folder.path);
  });

  setUp(() async {
    await AppDatabase.eraseAllData();
  });

  tearDownAll(() async {
    await AppDatabase.close();
  });

  test('Upgrading from version 1 keeps the links and their account', () async {
    // A version 1 database, as on a phone before this update.
    final String path = join(await getDatabasesPath(), AppDatabase.fileName);
    final Database old = await openDatabase(
      path,
      version: 1,
      onCreate: (Database db, int version) async {
        for (final String sql in AppDatabase.createTableStatements) {
          if (sql.contains('CREATE TABLE classroom_items')) {
            continue;
          }
          await db.execute(
            sql.replaceAll(
              'ignored INTEGER NOT NULL DEFAULT 0,\n  account_email TEXT)',
              'ignored INTEGER NOT NULL DEFAULT 0)',
            ),
          );
        }
        await AppDatabase.insertDefaults(db);
      },
    );
    await old.insert('settings', {
      'key': SettingsKeys.classroomEmail,
      'value': uni,
    });
    await old.insert('classroom_links', {
      'classroom_course_id': 'pdc',
      'classroom_name': 'PDC',
      'ignored': 0,
    });
    await old.close();

    final ClassroomRepo repo = ClassroomRepo();
    final List<ClassroomLink> links = await repo.getLinks();
    expect(links.single.accountEmail, uni);
    expect(links.single.ignored, isFalse); // still chosen
    expect(await SettingsRepo().getString(SettingsKeys.classroomAccounts), uni);
    expect(await repo.getItems('pdc'), isEmpty); // the new table exists
  });

  test("Today's announcements are found for linked, ticked classes", () async {
    final int courseId = await CourseRepo().saveCourse(
      const Course(name: 'MAD', creditHours: 3, color: 0xff123456),
    );
    final ClassroomRepo repo = ClassroomRepo();
    await repo.refreshCourses(const [
      ClassroomLink(
        classroomCourseId: 'mad',
        classroomName: 'MAD',
        accountEmail: uni,
      ),
      ClassroomLink(
        classroomCourseId: 'other',
        classroomName: 'Other',
        accountEmail: uni,
      ),
    ]);
    await repo.saveCourseChoices(uni, {'mad': courseId, 'other': null});
    await repo.saveItems('mad', 'announcement', [
      ClassroomItem(
        id: 'today',
        classroomCourseId: 'mad',
        kind: 'announcement',
        title: 'No class today',
        postedAt: DateTime(2026, 12, 18, 8).toIso8601String(),
      ),
      ClassroomItem(
        id: 'yesterday',
        classroomCourseId: 'mad',
        kind: 'announcement',
        title: 'Quiz tomorrow',
        postedAt: DateTime(2026, 12, 17, 8).toIso8601String(),
      ),
    ]);
    // A Classroom-only class has no timetable class to cancel.
    await repo.saveItems('other', 'announcement', [
      ClassroomItem(
        id: 'other-today',
        classroomCourseId: 'other',
        kind: 'announcement',
        title: 'No class today',
        postedAt: DateTime(2026, 12, 18, 9).toIso8601String(),
      ),
    ]);

    final Map<int, List<ClassroomItem>> found = await repo.getAnnouncementsOn(
      DateTime(2026, 12, 18),
    );
    expect(found.keys, [courseId]);
    expect(found[courseId]!.single.id, 'today');
  });

  test(
    'Two accounts: choose courses, sync, reconnect and disconnect',
    () async {
      final CourseRepo courseRepo = CourseRepo();
      final int pdcId = await courseRepo.saveCourse(
        const Course(
          name: 'Parallel and Distributed Computing',
          shortName: 'PDC',
          creditHours: 3,
          color: 0xff123456,
        ),
      );
      final _FakeGoogle google = _FakeGoogle();
      final ClassroomRepo classroomRepo = ClassroomRepo();
      final TaskRepo taskRepo = TaskRepo();
      final SettingsRepo settingsRepo = SettingsRepo();
      final ClassroomSyncCoordinator coordinator = ClassroomSyncCoordinator(
        classroomService: google,
        classroomRepo: classroomRepo,
        courseRepo: courseRepo,
        settingsRepo: settingsRepo,
        taskRepo: taskRepo,
        notificationService: _QuietNotifications(settingsRepo),
      );

      // The university account: PDC matches the timetable course, FYP doesn't,
      // and an old class from last semester is still active.
      google.classes[uni] = {
        'pdc': 'PDC Fall 2026',
        'fyp': 'FYP F-23',
        'old': 'Discrete Maths',
      };
      google.work['pdc'] = [_work('pdc-lab', 'Lab 3', due: true)];
      google.work['fyp'] = [
        _work('fyp-prop', 'Proposal', due: true),
        _work('fyp-read', 'Reading notes', due: false),
      ];
      google.work['old'] = [_work('old-1', 'Old quiz', due: true)];

      expect(await coordinator.connectAccount(), uni);
      final List<ClassroomCourseChoice> choices = await coordinator
          .getCourseChoices(uni);
      final Map<String, ClassroomCourseChoice> byId = {
        for (final ClassroomCourseChoice choice in choices)
          choice.link.classroomCourseId: choice,
      };
      // First time: only the class matching a timetable course is ticked.
      expect(byId['pdc']!.chosen, isTrue);
      expect(byId['pdc']!.courseId, pdcId);
      expect(byId['fyp']!.chosen, isFalse);
      expect(byId['old']!.chosen, isFalse);

      // The student also ticks FYP, which stays Classroom only.
      await coordinator.saveCourseChoices(uni, {'pdc': pdcId, 'fyp': null});

      List<Task> tasks = await taskRepo.getTasks(done: false);
      expect(tasks.map((Task task) => task.externalId).toSet(), {
        'pdc-lab',
        'fyp-prop',
      });
      expect(
        tasks.singleWhere((Task task) => task.externalId == 'pdc-lab').courseId,
        pdcId,
      );
      expect(
        tasks
            .singleWhere((Task task) => task.externalId == 'fyp-prop')
            .courseId,
        isNull,
      );
      // Tasks labels Classroom-only work with the class name.
      final Map<String, String> names = await classroomRepo
          .getClassNamesByWorkId();
      expect(names['fyp-prop'], 'FYP F-23');
      // Work with no due date is saved as an item, not a task.
      expect((await classroomRepo.getItems('fyp')).length, 2);
      expect(await classroomRepo.getItems('old'), isEmpty);

      // A second, personal account.
      google.classes[gmail] = {'quran': 'Quran Tafseer'};
      google.work['quran'] = [_work('quran-1', 'Surah notes', due: true)];
      expect(await coordinator.connectAccount(), gmail);
      await coordinator.saveCourseChoices(gmail, {'quran': null});
      expect(await coordinator.getAccounts(), [uni, gmail]);
      tasks = await taskRepo.getTasks(done: false);
      expect(tasks, hasLength(3));

      // Google wants the university account reconnected; the Gmail one still
      // syncs, and nothing of the university account is lost.
      google.expired.add(uni);
      google.work['quran'] = [
        _work('quran-1', 'Surah notes', due: true),
        _work('quran-2', 'Ayah list', due: true),
      ];
      final ClassroomSyncReport report = await coordinator.syncNow();
      expect(report.expiredAccounts, {uni});
      expect(await coordinator.getExpiredAccounts(), {uni});
      expect(
        await settingsRepo.getString(SettingsKeys.classroomNeedsReconnect),
        '1',
      );
      tasks = await taskRepo.getTasks(done: false);
      expect(tasks, hasLength(4));

      // Reconnecting clears it. The teacher deleted the FYP proposal, so its
      // unfinished task goes.
      google.expired.clear();
      google.work['fyp'] = [_work('fyp-read', 'Reading notes', due: false)];
      await coordinator.reconnectAccount(uni);
      expect(await coordinator.getExpiredAccounts(), isEmpty);
      tasks = await taskRepo.getTasks(done: false);
      expect(
        tasks.map((Task task) => task.externalId),
        isNot(contains('fyp-prop')),
      );

      // Disconnect only Gmail and delete its tasks.
      await coordinator.disconnectAccount(gmail, keepTasks: false);
      expect(await coordinator.getAccounts(), [uni]);
      tasks = await taskRepo.getTasks(done: false);
      expect(tasks.map((Task task) => task.externalId).toSet(), {'pdc-lab'});
      expect(await classroomRepo.getLinksForAccount(gmail), isEmpty);
      expect(google.forgotLastAccount, isFalse);

      // Disconnecting the last account keeps its tasks as manual ones.
      await coordinator.disconnectAccount(uni, keepTasks: true);
      expect(await coordinator.getAccounts(), isEmpty);
      expect(google.forgotLastAccount, isTrue);
      final Task kept = (await taskRepo.getTasks(done: false)).single;
      expect(kept.source, sourceManual);
      expect(
        await settingsRepo.getString(SettingsKeys.classroomConnected),
        '0',
      );
    },
  );
}

ClassroomCourseWorkData _work(String id, String title, {required bool due}) {
  return ClassroomCourseWorkData(
    id: id,
    title: title,
    workType: 'ASSIGNMENT',
    alternateLink: 'https://classroom.google.com/$id',
    dueYear: due ? 2030 : null,
    dueMonth: due ? 1 : null,
    dueDay: due ? 15 : null,
    dueHour: null,
    dueMinute: null,
  );
}

/// Stands in for Google: classes per account and coursework per class.
class _FakeGoogle extends ClassroomService {
  final Map<String, Map<String, String>> classes = {};
  final Map<String, List<ClassroomCourseWorkData>> work = {};
  final Set<String> expired = {};
  final List<String> _toConnect = [uni, gmail];
  bool forgotLastAccount = false;

  _FakeGoogle() : super(serverClientId: 'test');

  ClassroomConnection _connection(String email) {
    final List<ClassroomCourseData> data = [
      for (final MapEntry<String, String> entry in classes[email]!.entries)
        ClassroomCourseData(id: entry.key, name: entry.value),
    ];
    return ClassroomConnection(
      email: email,
      courses: mapClassroomCourses(data, accountEmail: email),
    );
  }

  @override
  Future<ClassroomConnection> connectAccount() async {
    return _connection(_toConnect.removeAt(0));
  }

  @override
  Future<ClassroomConnection> reconnectAccount(String email) async {
    return _connection(email);
  }

  @override
  Future<ClassroomSyncResult?> syncAccount(
    String email,
    List<ClassroomLink> chosenLinks, {
    DateTime? now,
  }) async {
    if (expired.contains(email)) {
      return null;
    }
    final List<Task> tasks = [];
    final Set<int> linkedCourseIds = {};
    final Map<String, List<ClassroomCourseWorkData>> chosenWork = {};
    for (final ClassroomLink link in chosenLinks) {
      chosenWork[link.classroomCourseId] = work[link.classroomCourseId] ?? [];
      if (link.courseId != null) {
        linkedCourseIds.add(link.courseId!);
      }
      tasks.addAll(
        mapClassroomTasks(
          courseId: link.courseId,
          courseWork: chosenWork[link.classroomCourseId]!,
          submissions: const [],
          now: now,
        ),
      );
    }
    return ClassroomSyncResult(
      email: email,
      courses: _connection(email).courses,
      tasks: tasks,
      returnedCourseWorkIds: {for (final Task task in tasks) task.externalId!},
      submissionStates: const {},
      linkedCourseIds: linkedCourseIds,
      workItems: {
        for (final MapEntry<String, List<ClassroomCourseWorkData>> entry
            in chosenWork.entries)
          entry.key: mapClassroomWorkItems(
            classroomCourseId: entry.key,
            courseWork: entry.value,
            submissions: const [],
          ),
      },
    );
  }

  @override
  Future<void> forgetAccount({required bool lastAccount}) async {
    forgotLastAccount = lastAccount;
  }
}

class _QuietNotifications extends NotificationService {
  _QuietNotifications(SettingsRepo settingsRepo)
    : super(
        settingsRepo: settingsRepo,
        timetableRepo: TimetableRepo(settingsRepo: settingsRepo),
        attendanceRepo: AttendanceRepo(settingsRepo: settingsRepo),
        taskRepo: TaskRepo(),
        busScheduleService: BusScheduleService(
          busRouteRepo: BusRouteRepo(),
          timetableRepo: TimetableEditorRepo(),
          attendanceRepo: AttendanceRepo(settingsRepo: settingsRepo),
        ),
      );

  @override
  Future<void> rescheduleAll({DateTime? now}) async {}
}
