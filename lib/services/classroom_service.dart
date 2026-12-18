// Authenticates on request and reads active Classroom courses (SPEC §6.9).
// Supports more than one Google account (schema v2): each account is synced
// silently by its email, and only prompts when the student taps Connect or
// Reconnect. The only file that uses Google packages. It also turns errors
// into friendly messages for the Classroom screen, Today and Tasks.

import 'dart:async';
import 'dart:io';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:googleapis/classroom/v1.dart' as classroom_api;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import '../logic/classroom_items.dart';
import '../logic/classroom_mapper.dart';
import '../models/classroom_course_data.dart';
import '../models/classroom_course_work_data.dart';
import '../models/classroom_item.dart';
import '../models/classroom_link.dart';
import '../models/classroom_post_data.dart';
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

/// Everything read from one Google account in one sync.
class ClassroomSyncResult {
  final String email;
  final List<ClassroomLink> courses;
  final List<Task> tasks;
  final Set<String> returnedCourseWorkIds;
  final Map<String, String> submissionStates;
  final Set<int> linkedCourseIds;

  /// The coursework of each synced class, keyed by Classroom class id.
  final Map<String, List<ClassroomItem>> workItems;

  /// Materials and announcements of each class whose posts could be read.
  /// A class missing here keeps what was saved before.
  final Map<String, List<ClassroomItem>> materialItems;
  final Map<String, List<ClassroomItem>> announcementItems;

  const ClassroomSyncResult({
    required this.email,
    required this.courses,
    required this.tasks,
    required this.returnedCourseWorkIds,
    required this.submissionStates,
    required this.linkedCourseIds,
    this.workItems = const {},
    this.materialItems = const {},
    this.announcementItems = const {},
  });
}

class ClassroomConnection {
  final String email;
  final List<ClassroomLink> courses;

  const ClassroomConnection({required this.email, required this.courses});
}

class ClassroomService {
  // Read-only scopes only (SPEC §6.9). Materials and announcements were
  // added in schema v2 for the Classroom tab.
  static const List<String> _readOnlyScopes = [
    'https://www.googleapis.com/auth/classroom.courses.readonly',
    'https://www.googleapis.com/auth/classroom.coursework.me.readonly',
    'https://www.googleapis.com/auth/classroom.student-submissions.me.readonly',
    'https://www.googleapis.com/auth/classroom.courseworkmaterials.readonly',
    'https://www.googleapis.com/auth/classroom.announcements.readonly',
  ];

  final String? _serverClientId;
  final GoogleSignIn _googleSignIn;
  Future<void>? _initialization;

  ClassroomService({this._serverClientId, GoogleSignIn? googleSignIn})
    : _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  /// True when this build has a Google client ID, so Connect can work.
  bool get isConfigured {
    final String? serverClientId = _serverClientId?.trim();
    return serverClientId != null && serverClientId.isNotEmpty;
  }

  /// After the student taps Connect or Add another account: Google shows its
  /// account picker and consent screen, then the account's classes are read.
  Future<ClassroomConnection> connectAccount() async {
    await _ensureInitialized();
    if (!_googleSignIn.supportsAuthenticate()) {
      throw StateError('Google sign-in is unavailable on this device.');
    }
    final GoogleSignInAccount account = await _googleSignIn.authenticate();
    final GoogleSignInClientAuthorization authorization = await account
        .authorizationClient
        .authorizeScopes(_readOnlyScopes);
    return _loadConnection(authorization, account.email);
  }

  /// After the student taps Reconnect for one account: asks Google again for
  /// that account only (no account picker), then reads its classes.
  Future<ClassroomConnection> reconnectAccount(String email) async {
    final GoogleSignInClientAuthorization? authorization =
        await _authorizationFor(email, prompt: true);
    if (authorization == null) {
      throw const GoogleSignInException(
        code: GoogleSignInExceptionCode.canceled,
      );
    }
    return _loadConnection(authorization, email);
  }

  /// Syncs one account without showing anything. Returns null when Google
  /// needs the student to reconnect that account (e.g. after 7 days in
  /// Testing mode, or after new scopes were added).
  Future<ClassroomSyncResult?> syncAccount(
    String email,
    List<ClassroomLink> chosenLinks, {
    DateTime? now,
  }) async {
    final GoogleSignInClientAuthorization? authorization =
        await _authorizationFor(email, prompt: false);
    if (authorization == null) {
      return null;
    }
    final client = authorization.authClient(scopes: _readOnlyScopes);
    try {
      final classroom_api.ClassroomApi classroom = classroom_api.ClassroomApi(
        client,
      );
      return await _syncChosenCourses(
        classroom,
        chosenLinks,
        email: email,
        now: now,
      );
    } finally {
      client.close();
    }
  }

  /// Forgets an account. Disconnecting the last account also signs out of
  /// Google in this app. Errors are ignored: the local data is removed
  /// either way, and nothing on Google is changed.
  Future<void> forgetAccount({required bool lastAccount}) async {
    if (!lastAccount) {
      return;
    }
    try {
      await _ensureInitialized();
      await _googleSignIn.disconnect();
    } catch (error) {
      debugPrint('Google sign-out after disconnect failed: $error');
    }
  }

  /// Gets an access token for one account by its email. With [prompt] false
  /// it never shows anything and returns null if Google needs the student.
  Future<GoogleSignInClientAuthorization?> _authorizationFor(
    String email, {
    required bool prompt,
  }) async {
    await _ensureInitialized();
    // google_sign_in only targets the last signed-in account, so the
    // platform call is used to pick the account by email.
    final ClientAuthorizationTokenData? tokens = await GoogleSignInPlatform
        .instance
        .clientAuthorizationTokensForScopes(
          ClientAuthorizationTokensForScopesParameters(
            request: AuthorizationRequestDetails(
              scopes: _readOnlyScopes,
              userId: null,
              email: email,
              promptIfUnauthorized: prompt,
            ),
          ),
        );
    if (tokens == null) {
      return null;
    }
    return GoogleSignInClientAuthorization(accessToken: tokens.accessToken);
  }

  Future<ClassroomConnection> _loadConnection(
    GoogleSignInClientAuthorization authorization,
    String email,
  ) async {
    final client = authorization.authClient(scopes: _readOnlyScopes);
    try {
      final classroom_api.ClassroomApi classroom = classroom_api.ClassroomApi(
        client,
      );
      final List<classroom_api.Course> courses = await _loadCourses(classroom);
      return ClassroomConnection(
        email: email,
        courses: _toLinks(courses, email),
      );
    } finally {
      client.close();
    }
  }

  List<ClassroomLink> _toLinks(
    List<classroom_api.Course> courses,
    String email,
  ) {
    return mapClassroomCourses(
      courses
          .map(
            (classroom_api.Course course) => ClassroomCourseData(
              id: course.id,
              name: course.name,
              section: course.section,
            ),
          )
          .toList(),
      accountEmail: email,
    );
  }

  Future<ClassroomSyncResult> _syncChosenCourses(
    classroom_api.ClassroomApi classroom,
    List<ClassroomLink> links, {
    required String email,
    DateTime? now,
  }) async {
    final List<classroom_api.Course> activeCourses = await _loadCourses(
      classroom,
    );
    final List<ClassroomLink> courseLinks = _toLinks(activeCourses, email);
    final Set<String> activeCourseIds = courseLinks
        .map((ClassroomLink link) => link.classroomCourseId)
        .toSet();

    final List<Task> tasks = [];
    final Set<String> returnedCourseWorkIds = {};
    final Map<String, String> submissionStates = {};
    final Set<int> linkedCourseIds = {};
    final Map<String, List<ClassroomItem>> workItems = {};
    final Map<String, List<ClassroomItem>> materialItems = {};
    final Map<String, List<ClassroomItem>> announcementItems = {};

    for (final ClassroomLink link in links) {
      if (link.ignored || !activeCourseIds.contains(link.classroomCourseId)) {
        continue;
      }
      final int? courseId = link.courseId;
      if (courseId != null) {
        linkedCourseIds.add(courseId);
      }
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
      workItems[link.classroomCourseId] = mapClassroomWorkItems(
        classroomCourseId: link.classroomCourseId,
        courseWork: workData,
        submissions: submissionData,
      );

      // Materials and announcements are extras for the Classroom tab: if
      // Google refuses them (e.g. the teacher turned the stream off), the
      // tasks above still sync and the saved copies are kept.
      try {
        materialItems[link.classroomCourseId] = mapClassroomPosts(
          classroomCourseId: link.classroomCourseId,
          kind: 'material',
          posts: await _loadMaterials(classroom, link.classroomCourseId),
        );
        announcementItems[link.classroomCourseId] = mapClassroomPosts(
          classroomCourseId: link.classroomCourseId,
          kind: 'announcement',
          posts: await _loadAnnouncements(classroom, link.classroomCourseId),
        );
      } on classroom_api.DetailedApiRequestError catch (error) {
        if (error.status == 401) {
          rethrow;
        }
        debugPrint('Skipped Classroom materials: $error');
      }
    }

    return ClassroomSyncResult(
      email: email,
      courses: courseLinks,
      tasks: tasks,
      returnedCourseWorkIds: returnedCourseWorkIds,
      submissionStates: submissionStates,
      linkedCourseIds: linkedCourseIds,
      workItems: workItems,
      materialItems: materialItems,
      announcementItems: announcementItems,
    );
  }

  Future<List<ClassroomPostData>> _loadMaterials(
    classroom_api.ClassroomApi classroom,
    String courseId,
  ) async {
    final List<ClassroomPostData> posts = [];
    String? pageToken;
    do {
      final classroom_api.ListCourseWorkMaterialResponse response =
          await classroom.courses.courseWorkMaterials.list(
            courseId,
            pageToken: pageToken,
          );
      for (final classroom_api.CourseWorkMaterial material
          in response.courseWorkMaterial ??
              <classroom_api.CourseWorkMaterial>[]) {
        posts.add(
          ClassroomPostData(
            id: material.id,
            title: material.title,
            text: material.description,
            creationTime: material.creationTime,
            alternateLink: material.alternateLink,
            attachments: _toAttachments(material.materials),
          ),
        );
      }
      pageToken = response.nextPageToken;
    } while (pageToken != null && pageToken.isNotEmpty);
    return posts;
  }

  Future<List<ClassroomPostData>> _loadAnnouncements(
    classroom_api.ClassroomApi classroom,
    String courseId,
  ) async {
    final List<ClassroomPostData> posts = [];
    String? pageToken;
    do {
      final classroom_api.ListAnnouncementsResponse response = await classroom
          .courses
          .announcements
          .list(courseId, pageToken: pageToken);
      for (final classroom_api.Announcement announcement
          in response.announcements ?? <classroom_api.Announcement>[]) {
        posts.add(
          ClassroomPostData(
            id: announcement.id,
            text: announcement.text,
            creationTime: announcement.creationTime,
            alternateLink: announcement.alternateLink,
            attachments: _toAttachments(announcement.materials),
          ),
        );
      }
      pageToken = response.nextPageToken;
    } while (pageToken != null && pageToken.isNotEmpty);
    return posts;
  }

  /// Drive files, YouTube videos, links and forms, as title + link.
  /// Files open in Classroom or Drive; nothing is downloaded.
  List<ClassroomAttachmentData> _toAttachments(
    List<classroom_api.Material>? materials,
  ) {
    final List<ClassroomAttachmentData> attachments = [];
    for (final classroom_api.Material material
        in materials ?? <classroom_api.Material>[]) {
      final classroom_api.DriveFile? file = material.driveFile?.driveFile;
      if (file != null) {
        attachments.add(
          ClassroomAttachmentData(title: file.title, url: file.alternateLink),
        );
      } else if (material.youtubeVideo != null) {
        attachments.add(
          ClassroomAttachmentData(
            title: material.youtubeVideo!.title,
            url: material.youtubeVideo!.alternateLink,
          ),
        );
      } else if (material.link != null) {
        attachments.add(
          ClassroomAttachmentData(
            title: material.link!.title,
            url: material.link!.url,
          ),
        );
      } else if (material.form != null) {
        attachments.add(
          ClassroomAttachmentData(
            title: material.form!.title,
            url: material.form!.formUrl,
          ),
        );
      }
    }
    return attachments;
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
      description: work.description,
      creationTime: work.creationTime,
      maxPoints: work.maxPoints,
      attachments: _toAttachments(work.materials),
    );
  }

  ClassroomSubmissionData _toSubmissionData(
    classroom_api.StudentSubmission submission,
  ) {
    return ClassroomSubmissionData(
      courseWorkId: submission.courseWorkId,
      state: submission.state,
      late: submission.late ?? false,
      assignedGrade: submission.assignedGrade,
    );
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
