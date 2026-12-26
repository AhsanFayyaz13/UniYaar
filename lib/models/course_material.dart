// One offline course note or document, keyed to courses.id.
class CourseMaterial {
  final int id, courseId;
  final String title, category, content, semester, createdAt, updatedAt;
  final bool pinned;
  final String? fileName, filePath;
  final int? fileSize;
  CourseMaterial.fromMap(Map<String, Object?> row)
    : id = row['id'] as int,
      courseId = row['course_id'] as int,
      title = row['title'] as String,
      category = row['category'] as String,
      content = row['content'] as String,
      semester = row['semester'] as String,
      pinned = row['is_pinned'] == 1,
      fileName = row['file_name'] as String?,
      filePath = row['file_path'] as String?,
      fileSize = row['file_size'] as int?,
      createdAt = row['created_at'] as String,
      updatedAt = row['updated_at'] as String;
  Map<String, Object?> toMap() => {
    'id': id,
    'course_id': courseId,
    'title': title,
    'category': category,
    'content': content,
    'semester': semester,
    'is_pinned': pinned ? 1 : 0,
    'file_name': fileName,
    'file_path': filePath,
    'file_size': fileSize,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };
}
