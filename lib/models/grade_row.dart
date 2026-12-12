// One row of the grading scale, e.g. A from 80% = 4.00 (table `grade_scale`, SPEC §6.3).

class GradeRow {
  final int? id;
  final String letter;
  final double minPercent;
  final double points;

  const GradeRow({
    this.id,
    required this.letter,
    required this.minPercent,
    required this.points,
  });

  factory GradeRow.fromMap(Map<String, Object?> map) {
    return GradeRow(
      id: map['id'] as int?,
      letter: map['letter'] as String,
      minPercent: (map['min_percent'] as num).toDouble(),
      points: (map['points'] as num).toDouble(),
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'letter': letter,
      'min_percent': minPercent,
      'points': points,
    };
  }
}
