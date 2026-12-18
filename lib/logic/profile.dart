// Pure helpers for the student profile (About you, setup wizard, Today and
// More): the suggested semester name, the one-line profile summary and the
// initials shown when there is no photo.

/// Suggests a semester name from today's date and the student's semester.
///
/// Rule: January to June is the Spring semester, July to December is Fall.
/// The semester number is added when it is known.
/// Example: 18 Dec 2026 with semester 7 gives "Fall 2026 · Semester 7";
/// 10 Feb 2027 with no semester gives "Spring 2027".
String suggestedSemesterName(DateTime today, int? semesterNumber) {
  final String season = today.month <= 6 ? 'Spring' : 'Fall';
  final String name = '$season ${today.year}';
  if (semesterNumber == null) {
    return name;
  }
  return '$name · Semester $semesterNumber';
}

/// One line describing the student, from the parts that are filled in.
///
/// Example: degree "BSCS", semester "7", batch "BSCS F23 C" gives
/// "BSCS · Semester 7 · BSCS F23 C". Empty parts are left out, so only
/// semester "3" gives "Semester 3", and nothing gives "".
String profileSummary({
  required String degree,
  required String semester,
  required String batch,
}) {
  final List<String> parts = [];
  if (degree.trim().isNotEmpty) {
    parts.add(degree.trim());
  }
  if (semester.trim().isNotEmpty) {
    parts.add('Semester ${semester.trim()}');
  }
  if (batch.trim().isNotEmpty) {
    parts.add(batch.trim());
  }
  return parts.join(' · ');
}

/// Up to two initials for the avatar when there is no photo.
///
/// Example: "Ahsan Fayyaz" gives "AF", "ahsan" gives "A", "" gives "".
String initialsFor(String name) {
  final List<String> words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((String word) => word.isNotEmpty)
      .toList();
  String initials = '';
  for (final String word in words.take(2)) {
    initials += word[0].toUpperCase();
  }
  return initials;
}
