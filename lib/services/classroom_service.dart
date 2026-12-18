// Authenticates on request and reads active Classroom courses (SPEC §6.9).
// The only file that uses Google packages. It also turns errors into
// friendly messages for the Classroom screen, Today and Tasks.

import 'dart:async';
import 'dart:io';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:googleapis/classroom/v1.dart' as classroom_api;
import 'package:google_sign_in/google_sign_in.dart';

import '../logic/classroom_mapper.dart';
import '../models/classroom_course_data.dart';
import '../models/classroom_course_work_data.dart';
import '../models/classroom_link.dart';
import '../models/classroom_submission_data.dart';
import '../models/task.dart';

/// SPEC §12 "Classroom blocked" notice, word for word.
const String classroomBlockedNotice =
    "Your university hasn't allowed this app to read Google Classroom. You can "
    'still add tasks by hand, or ask your IT department to allow it.';

/// What went wrong with a Classroom action, in terms the student understands.
enum ClassroomProblem {
  notConfigured,
  cancelled,
  blocked,
  signInExpired,
  offline,
  other,
}

/// Thrown when the build has no Google client ID (SPEC §10 not done).
class ClassroomNotConfiguredException implements Exception {
  const ClassroomNotConfiguredException();

  @override
  String toString() => 'Google Classroom is not configured for this build.';
}

/// Sorts an error from Google sign-in or the Classroom API into a problem.
///
/// Example: an HTTP 403 from Classroom → blocked; 401 → signInExpired;
/// no internet → offline; the student closing the sign-in → cancelled.
ClassroomProblem classroomProblemFor(Object error) {
  if (error is ClassroomNotConfiguredException) {
    return ClassroomProblem.notConfigured;
  }
  if (error is GoogleSignInException) {
    if (error.code == GoogleSignInExceptionCode.canceled ||
        error.code == GoogleSignInExceptionCode.interrupted) {
      return ClassroomProblem.cancelled;
    }
    if (error.code == GoogleSignInExceptionCode.clientConfigurationError ||
        error.code == GoogleSignInExceptionCode.providerConfigurationError) {
      return ClassroomProblem.notConfigured;
    }
    // Google reports a missing Android OAuth client (wrong package name or
    // SHA-1 in Google Cloud) as an unknown error with code 28444.
    final String description = error.description ?? '';
    if (description.contains('28444') ||
        description.contains('Developer console is not set up')) {
      return ClassroomProblem.notConfigured;
    }
    return ClassroomProblem.other;
  }
  if (error is classroom_api.DetailedApiRequestError) {
    if (error.status == 401) {
      return ClassroomProblem.signInExpired;
    }
    if (error.status == 403) {
      return ClassroomProblem.blocked;
    }
    return ClassroomProblem.other;
  }
  if (error is SocketException || error is TimeoutException) {
    return ClassroomProblem.offline;
  }
  // http's ClientException (no internet) isn't a direct dependency, so check
  // its name instead of importing it.
  if (error.runtimeType.toString() == 'ClientException') {
    return ClassroomProblem.offline;
  }
  return ClassroomProblem.other;
}

/// The message shown to the student for each problem.
String classroomProblemMessage(ClassroomProblem problem) {
  switch (problem) {
    case ClassroomProblem.notConfigured:
      return "Google Classroom isn't set up in this version of UniYaar. "
          'You can still add tasks by hand.';
    case ClassroomProblem.cancelled:
      return 'Google sign-in was cancelled.';
    case ClassroomProblem.blocked:
      return classroomBlockedNotice;
    case ClassroomProblem.signInExpired:
      return 'Your Google sign-in has expired. Tap Reconnect Classroom.';
    case ClassroomProblem.offline:
      return "You're offline. Your saved tasks are kept, and UniYaar will "
          "sync when you're back online.";
    case ClassroomProblem.other:
      return "Classroom sync didn't work. Your saved courses and tasks were kept.";
  }
}

class ClassroomSyncResult {
  final String email;
  final List<ClassroomLink> courses;
  final List<Task> tasks;
  final Set<String> returnedCourseWorkIds;
  final Map<String, String> submissionStates;
  final Set<int> linkedCourseIds;

  const ClassroomSyncResult({
    required this.email,
    required this.courses,
    required this.tasks,
    required this.returnedCourseWorkIds,
    required this.submissionStates,
    required this.linkedCourseIds,
  });
}

class ClassroomConnection {
  final String email;
  final List<ClassroomLink> courses;

  const ClassroomConnection({required this.email, required this.courses});
}

class ClassroomService {
  static const List<String> _readOnlyScopes = [
    'https://www.googleapis.com/auth/classroom.courses.readonly',
    'https://www.googleapis.com/auth/classroom.coursework.me.readonly',
    'https://www.googleapis.com/auth/classroom.student-submissions.me.readonly',
  ];

  final String? _serverClientId;
  final GoogleSignIn _googleSignIn;
  Future<void>? _initialization;

  ClassroomService({this._serverClientId, GoogleSignIn? googleSignIn})
    : _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  /// Signs in after a user action and lists active courses with read-only scope.
  Future<ClassroomConnection> connectAndLoadCourses() async {
    return _withInteractiveApi<ClassroomConnection>((
      classroom_api.ClassroomApi classroom,
      String email,
    ) async {
      final List<classroom_api.Course> courses = await _loadCourses(classroom);
      final List<ClassroomCourseData> courseData = courses
          .map(
            (classroom_api.Course course) => ClassroomCourseData(
              id: course.id,
              name: course.name,
              section: course.section,
            ),
          )
          .toList();
      return ClassroomConnection(
        email: email,
        courses: mapClassroomCourses(courseData),
      );
    });
  }

  /// Fetches linked coursework and submissions without changing Classroom data.
  Future<ClassroomSyncResult> syncLinkedCourses(
    List<ClassroomLink> links, {
    DateTime? now,
  }) async {
    return _withInteractiveApi<ClassroomSyncResult>(
      (classroom_api.ClassroomApi classroom, String email) =>
          _syncLinkedCourses(classroom, links, email: email, now: now),
    );
  }

  /// True when this build has a Google client ID, so Connect can work.
  bool get isConfigured {
    final String? serverClientId = _serverClientId?.trim();
    return serverClientId != null && serverClientId.isNotEmpty;
  }

  /// Attempts a non-interactive sync for an already-authorized Google account.
  /// Returns null when the student has to sign in again.
  Future<ClassroomSyncResult?> syncIfAuthorized(
    List<ClassroomLink> links, {
    DateTime? now,
  }) async {
    await _ensureInitialized();
    final Future<GoogleSignInAccount?>? signInAttempt = _googleSignIn
        .attemptLightweightAuthentication();
    if (signInAttempt == null) {
      return null;
    }
    final GoogleSignInAccount? account = await signInAttempt;
    if (account == null) {
      return null;
    }
    final authorization = await account.authorizationClient
        .authorizationForScopes(_readOnlyScopes);
    if (authorization == null) {
      return null;
    }
    final client = authorization.authClient(scopes: _readOnlyScopes);
    try {
      final classroom_api.ClassroomApi classroom = classroom_api.ClassroomApi(
        client,
      );
      return await _syncLinkedCourses(
        classroom,
        links,
        email: account.email,
        now: now,
      );
    } finally {
      client.close();
    }
  }

  Future<ClassroomSyncResult> _syncLinkedCourses(
    classroom_api.ClassroomApi classroom,
    List<ClassroomLink> links, {
    required String email,
    DateTime? now,
  }) async {
    final List<classroom_api.Course> activeCourses = await _loadCourses(
      classroom,
    );
    final List<ClassroomLink> courseLinks = mapClassroomCourses(
      activeCourses
          .map(
            (classroom_api.Course course) => ClassroomCourseData(
              id: course.id,
              name: course.name,
              section: course.section,
            ),
          )
          .toList(),
    );
    final Set<String> activeCourseIds = courseLinks
        .map((ClassroomLink link) => link.classroomCourseId)
        .toSet();

    final List<Task> tasks = [];
    final Set<String> returnedCourseWorkIds = {};
    final Map<String, String> submissionStates = {};
    final Set<int> linkedCourseIds = {};

    for (final ClassroomLink link in links) {
      final int? courseId = link.courseId;
      if (link.ignored ||
          courseId == null ||
          !activeCourseIds.contains(link.classroomCourseId)) {
        continue;
      }
      linkedCourseIds.add(courseId);
      final List<classroom_api.CourseWork> work = await _loadCourseWork(
        classroom,
        link.classroomCourseId,
      );
      final List<classroom_api.StudentSubmission> submissions =
          await _loadSubmissions(classroom, link.classroomCourseId);
      final List<ClassroomCourseWorkData> workData = work
          .map(_toCourseWorkData)
          .toList();
      final List<ClassroomSubmissionData> submissionData = submissions
          .map(_toSubmissionData)
          .toList();

      for (final ClassroomSubmissionData submission in submissionData) {
        final String? id = submission.courseWorkId?.trim();
        final String? state = submission.state?.trim();
        if (id != null && id.isNotEmpty && state != null && state.isNotEmpty) {
          submissionStates[id] = state;
        }
      }
      final List<Task> mappedTasks = mapClassroomTasks(
        courseId: courseId,
        courseWork: workData,
        submissions: submissionData,
        now: now,
      );
      for (final Task task in mappedTasks) {
        final String? externalId = task.externalId;
        if (externalId != null) {
          returnedCourseWorkIds.add(externalId);
        }
      }
      tasks.addAll(mappedTasks);
    }

    return ClassroomSyncResult(
      email: email,
      courses: courseLinks,
      tasks: tasks,
      returnedCourseWorkIds: returnedCourseWorkIds,
      submissionStates: submissionStates,
      linkedCourseIds: linkedCourseIds,
    );
  }

  Future<T> _withInteractiveApi<T>(
    Future<T> Function(classroom_api.ClassroomApi classroom, String email)
    action,
  ) async {
    await _ensureInitialized();
    if (!_googleSignIn.supportsAuthenticate()) {
      throw StateError('Google sign-in is unavailable on this device.');
    }

    final GoogleSignInAccount account = await _googleSignIn.authenticate();
    final authorization = await account.authorizationClient.authorizeScopes(
      _readOnlyScopes,
    );
    final client = authorization.authClient(scopes: _readOnlyScopes);
    try {
      final classroom_api.ClassroomApi classroom = classroom_api.ClassroomApi(
        client,
      );
      return await action(classroom, account.email);
    } finally {
      client.close();
    }
  }

  Future<List<classroom_api.Course>> _loadCourses(
    classroom_api.ClassroomApi classroom,
  ) async {
    final List<classroom_api.Course> courses = [];
    String? pageToken;
    do {
      final classroom_api.ListCoursesResponse response = await classroom.courses
          .list(
            studentId: 'me',
            courseStates: ['ACTIVE'],
            pageToken: pageToken,
          );
      courses.addAll(response.courses ?? <classroom_api.Course>[]);
      pageToken = response.nextPageToken;
    } while (pageToken != null && pageToken.isNotEmpty);
    return courses;
  }

  Future<List<classroom_api.CourseWork>> _loadCourseWork(
    classroom_api.ClassroomApi classroom,
    String courseId,
  ) async {
    final List<classroom_api.CourseWork> courseWork = [];
    String? pageToken;
    do {
      final classroom_api.ListCourseWorkResponse response = await classroom
          .courses
          .courseWork
          .list(courseId, pageToken: pageToken);
      courseWork.addAll(response.courseWork ?? <classroom_api.CourseWork>[]);
      pageToken = response.nextPageToken;
    } while (pageToken != null && pageToken.isNotEmpty);
    return courseWork;
  }

  Future<List<classroom_api.StudentSubmission>> _loadSubmissions(
    classroom_api.ClassroomApi classroom,
    String courseId,
  ) async {
    final List<classroom_api.StudentSubmission> submissions = [];
    String? pageToken;
    do {
      final classroom_api.ListStudentSubmissionsResponse response =
          await classroom.courses.courseWork.studentSubmissions.list(
            courseId,
            '-',
            userId: 'me',
            pageToken: pageToken,
          );
      submissions.addAll(
        response.studentSubmissions ?? <classroom_api.StudentSubmission>[],
      );
      pageToken = response.nextPageToken;
    } while (pageToken != null && pageToken.isNotEmpty);
    return submissions;
  }

  ClassroomCourseWorkData _toCourseWorkData(classroom_api.CourseWork work) {
    return ClassroomCourseWorkData(
      id: work.id,
      title: work.title,
      workType: work.workType,
      alternateLink: work.alternateLink,
      dueYear: work.dueDate?.year,
      dueMonth: work.dueDate?.month,
      dueDay: work.dueDate?.day,
      dueHour: work.dueTime?.hours,
      dueMinute: work.dueTime?.minutes,
    );
  }

  ClassroomSubmissionData _toSubmissionData(
    classroom_api.StudentSubmission submission,
  ) {
    return ClassroomSubmissionData(
      courseWorkId: submission.courseWorkId,
      state: submission.state,
    );
  }

  /// Revokes the signed-in account's authorization when the user disconnects.
  Future<void> disconnect() async {
    await _ensureInitialized();
    await _googleSignIn.disconnect();
  }

  Future<void> _ensureInitialized() async {
    final String? serverClientId = _serverClientId?.trim();
    if (serverClientId == null || serverClientId.isEmpty) {
      // Set GOOGLE_SERVER_CLIENT_ID with --dart-define after SPEC §10.
      throw const ClassroomNotConfiguredException();
    }

    final Future<void> initialization = _initialization ??= _googleSignIn
        .initialize(serverClientId: serverClientId);
    try {
      await initialization;
    } catch (error) {
      if (identical(_initialization, initialization)) {
        _initialization = null;
      }
      rethrow;
    }
  }
}
