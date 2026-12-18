// Classes a student takes outside their own batch (e.g. a BSM or MISC
// course next to BSCS F23 C), remembered so a re-import keeps them and the
// exam import finds their exams (Import screen, SPEC §6.8 / §6.12).
// Pure functions, no Flutter, DB or network imports.

import 'timetable_parser.dart';

/// One extra class: the section it is taught in and its course code.
class ExtraClass {
  final String batch;

  /// Normalised course code, e.g. "MATH201".
  final String code;

  const ExtraClass({required this.batch, required this.code});

  @override
  bool operator ==(Object other) =>
      other is ExtraClass && other.batch == batch && other.code == code;

  @override
  int get hashCode => Object.hash(batch, code);
}

/// Saves the list as one setting: one "batch|code" per line, sorted, with
/// no duplicates.
/// Example: [BSM F23 A / MATH201, MISC / HUM110] → "BSM F23 A|MATH201\nMISC|HUM110".
String encodeExtraClasses(Iterable<ExtraClass> extras) {
  final Set<String> lines = {};
  for (final ExtraClass extra in extras) {
    final String batch = extra.batch.trim();
    final String code = extra.code.trim();
    if (batch.isNotEmpty && code.isNotEmpty) {
      lines.add('$batch|$code');
    }
  }
  final List<String> sorted = lines.toList()..sort();
  return sorted.join('\n');
}

/// Reads the setting back. Lines that aren't "batch|code" are skipped, so a
/// damaged setting just means fewer extras, never a crash.
/// Example: "MISC|HUM110\nnonsense" → [MISC / HUM110].
List<ExtraClass> decodeExtraClasses(String? saved) {
  final List<ExtraClass> extras = [];
  if (saved == null) {
    return extras;
  }
  for (final String line in saved.split('\n')) {
    final List<String> parts = line.split('|');
    if (parts.length != 2) {
      continue;
    }
    final String batch = parts[0].trim();
    final String code = parts[1].trim();
    if (batch.isNotEmpty && code.isNotEmpty) {
      extras.add(ExtraClass(batch: batch, code: code));
    }
  }
  return extras;
}

/// True when a timetable session or an exam is one of the saved extras:
/// its section text includes the extra's batch and its code is the same
/// (after normalising, so "math-201" equals "MATH201").
/// Example: batches "BSM F23 A/B", code "MATH 201", extra BSM F23 A / MATH201 → true.
bool matchesExtraClass(String batchesText, String? code, ExtraClass extra) {
  if (code == null) {
    return false;
  }
  return batchMatches(batchesText, extra.batch) &&
      normalizeCourseCode(code) == extra.code;
}
