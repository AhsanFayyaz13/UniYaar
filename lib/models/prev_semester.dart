// A finished semester (or one transcript line) used for CGPA (table `prev_semesters`, SPEC §6.3).

class PrevSemester {
  final int? id;
  final String name;
  final double gpa;
  final double creditHours;

  const PrevSemester({
    this.id,
    required this.name,
    required this.gpa,
    required this.creditHours,
  });

  factory PrevSemester.fromMap(Map<String, Object?> map) {
    return PrevSemester(
      id: map['id'] as int?,
      name: map['name'] as String,
      gpa: (map['gpa'] as num).toDouble(),
      creditHours: (map['credit_hours'] as num).toDouble(),
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'gpa': gpa,
      'credit_hours': creditHours,
    };
  }
}
