// Tests Classroom configuration failures (without starting a Google sign-in)
// and how errors become friendly messages (SPEC §6.9 errors, §12).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/classroom/v1.dart' as classroom_api;

import 'package:uniyaar/services/classroom_service.dart';

void main() {
  test(
    'Does not start authentication without the configured server client ID',
    () async {
      final ClassroomService service = ClassroomService();

      expect(service.isConfigured, isFalse);
      await expectLater(
        service.connectAndLoadCourses(),
        throwsA(isA<ClassroomNotConfiguredException>()),
      );
    },
  );

  test('A client ID makes the service configured', () {
    expect(
      ClassroomService(serverClientId: 'web-client-id').isConfigured,
      isTrue,
    );
  });

  test('Sorts errors into problems the student understands', () {
    expect(
      classroomProblemFor(const ClassroomNotConfiguredException()),
      ClassroomProblem.notConfigured,
    );
    expect(
      classroomProblemFor(
        const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
      ),
      ClassroomProblem.cancelled,
    );
    expect(
      classroomProblemFor(
        classroom_api.DetailedApiRequestError(403, 'Forbidden'),
      ),
      ClassroomProblem.blocked,
    );
    expect(
      classroomProblemFor(
        classroom_api.DetailedApiRequestError(401, 'Unauthorized'),
      ),
      ClassroomProblem.signInExpired,
    );
    expect(
      classroomProblemFor(const SocketException('No route')),
      ClassroomProblem.offline,
    );
    expect(classroomProblemFor(StateError('?')), ClassroomProblem.other);
    // What a phone reports when Google Cloud has no matching Android client.
    expect(
      classroomProblemFor(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: '[28444] Developer console is not set up correctly.',
        ),
      ),
      ClassroomProblem.notConfigured,
    );
  });

  test('A blocked university gets the SPEC §12 notice word for word', () {
    expect(
      classroomProblemMessage(ClassroomProblem.blocked),
      "Your university hasn't allowed this app to read Google Classroom. "
      'You can still add tasks by hand, or ask your IT department to allow it.',
    );
  });
}
