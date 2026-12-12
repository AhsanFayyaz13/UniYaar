// An assessment component of a course, e.g. Mid 25% (table `components`, SPEC §7).
// Used by Marks, "What do I need?" and Grades.

class Component {
  final int? id;
  final int courseId;
  final String name;
  final double weight; // percent of the course, all components total 100
  final double? plannedTotal; // e.g. Final out of 100
  final int sort;

  const Component({
    this.id,
    required this.courseId,
    required this.name,
    required this.weight,
    this.plannedTotal,
    this.sort = 0,
  });

  factory Component.fromMap(Map<String, Object?> map) {
    return Component(
      id: map['id'] as int?,
      courseId: map['course_id'] as int,
      name: map['name'] as String,
      weight: (map['weight'] as num).toDouble(),
      plannedTotal: (map['planned_total'] as num?)?.toDouble(),
      sort: map['sort'] as int,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'course_id': courseId,
      'name': name,
      'weight': weight,
      'planned_total': plannedTotal,
      'sort': sort,
    };
  }
}
