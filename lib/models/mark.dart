// One marked item inside a component, e.g. Quiz 1: 8/10 (table `marks`, SPEC §7).

class Mark {
  final int? id;
  final int componentId;
  final String title;
  final double obtained; // 0 <= obtained <= total
  final double total; // > 0
  final String? date; // YYYY-MM-DD

  const Mark({
    this.id,
    required this.componentId,
    required this.title,
    required this.obtained,
    required this.total,
    this.date,
  });

  factory Mark.fromMap(Map<String, Object?> map) {
    return Mark(
      id: map['id'] as int?,
      componentId: map['component_id'] as int,
      title: map['title'] as String,
      obtained: (map['obtained'] as num).toDouble(),
      total: (map['total'] as num).toDouble(),
      date: map['date'] as String?,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'component_id': componentId,
      'title': title,
      'obtained': obtained,
      'total': total,
      'date': date,
    };
  }
}
