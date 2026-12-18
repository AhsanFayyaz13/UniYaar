// Read-only fields of a Classroom material or announcement (and of the files
// attached to coursework), passed from the Google service to pure logic.

/// One attached file or link: a Drive file, YouTube video, link or form.
class ClassroomAttachmentData {
  final String? title;
  final String? url;

  const ClassroomAttachmentData({required this.title, required this.url});
}

/// A material (title + description) or an announcement (text only).
class ClassroomPostData {
  final String? id;
  final String? title; // null for announcements
  final String? text; // material description, or announcement text
  final String? creationTime; // UTC, RFC 3339
  final String? alternateLink;
  final List<ClassroomAttachmentData> attachments;

  const ClassroomPostData({
    required this.id,
    this.title,
    this.text,
    this.creationTime,
    this.alternateLink,
    this.attachments = const [],
  });
}
