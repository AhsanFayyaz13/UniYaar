// Tests Classroom configuration failures without starting a Google sign-in flow.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/services/classroom_service.dart';

void main() {
  test(
    'Does not start authentication without the configured server client ID',
    () async {
      final ClassroomService service = ClassroomService();

      await expectLater(
        service.connectAndLoadCourses(),
        throwsA(
          isA<StateError>().having(
            (StateError error) => error.message,
            'message',
            contains('GOOGLE_SERVER_CLIENT_ID'),
          ),
        ),
      );
    },
  );
}
