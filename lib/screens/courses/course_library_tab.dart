// Offline notes, lecture material and past assessments for one course.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:provider/provider.dart';

import '../../models/course_material.dart';
import '../../repositories/library_repo.dart';
import '../../services/library_files.dart';
import '../../widgets/local_search_field.dart';

const categories = {
  'Notes': Icons.edit_note,
  'Lecture slides': Icons.slideshow_outlined,
  'Past papers': Icons.history_edu_outlined,
  'Quizzes': Icons.quiz_outlined,
  'Assignments': Icons.assignment_outlined,
  'Lab manuals': Icons.science_outlined,
  'Books & references': Icons.menu_book_outlined,
  'Other': Icons.folder_outlined,
};

String _size(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1048576) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / 1048576).toStringAsFixed(1)} MB';
}

class CourseLibraryTab extends StatefulWidget {
  final int courseId;
  const CourseLibraryTab({super.key, required this.courseId});
  @override
  State<CourseLibraryTab> createState() => _LibraryState();
}

class _LibraryState extends State<CourseLibraryTab> {
  final search = TextEditingController();
  late final repo = context.read<LibraryRepo>();
  late Future<List<CourseMaterial>> items = repo.list(widget.courseId);
  String? category;
  bool picking = false;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void _reload() => setState(() {
    items = repo.list(widget.courseId);
  });
  void _error(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _edit({CourseMaterial? item, bool attach = false}) async {
    PlatformFile? picked;
    if (attach) {
      setState(() => picking = true);
      try {
        picked = await LibraryFiles.pick();
      } catch (_) {
        _error('Could not pick a file. Try again.');
      } finally {
        if (mounted) setState(() => picking = false);
      }
      if (picked == null || !mounted) return;
    }
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _MaterialEditor(
          repo: repo,
          courseId: widget.courseId,
          existing: item,
          picked: picked,
          category: category,
        ),
      ),
    );
    if (saved == true && mounted) {
      search.clear();
      category = null;
      _reload();
    }
  }

  Future<void> _action(CourseMaterial item, String action) async {
    try {
      if (action == 'edit') {
        await _edit(item: item);
        return;
      }
      if (action == 'open') {
        await LibraryFiles.open(item.filePath!);
        return;
      }
      if (action == 'pin') {
        await repo.pin(item, !item.pinned);
      } else if (action == 'remove') {
        final yes = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: const Text('Remove from Library?'),
            content: Text(
              'Delete “${item.title}” and its saved notes from this phone? Original files stay where they are.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Remove'),
              ),
            ],
          ),
        );
        if (yes != true || !mounted) return;
        await repo.remove(item);
      }
      if (mounted) _reload();
    } catch (_) {
      _error(
        action == 'open'
            ? 'Check that the file exists and a compatible viewer is installed.'
            : 'Could not update your library. Try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder(
      future: items,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: _reload,
              child: const Text('Retry loading library'),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snapshot.data!;
        final query = search.text.trim().toLowerCase();
        final visible = all
            .where(
              (e) =>
                  (category == null || e.category == category) &&
                  [
                    e.title,
                    e.content,
                    e.semester,
                    e.fileName ?? '',
                    e.category,
                  ].any((text) => text.toLowerCase().contains(query)),
            )
            .toList();
        final bytes = all.fold<int>(0, (n, e) => n + (e.fileSize ?? 0));
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 60),
          children: [
            Card(
              color: theme.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Course library', style: theme.textTheme.titleLarge),
                    Text('${all.length} saved · ${_size(bytes)} in files'),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilledButton.icon(
                          onPressed: picking ? null : () => _edit(),
                          icon: const Icon(Icons.edit_note),
                          label: const Text('New note'),
                        ),
                        OutlinedButton.icon(
                          onPressed: picking ? null : () => _edit(attach: true),
                          icon: const Icon(Icons.attach_file),
                          label: const Text('Add file'),
                        ),
                      ],
                    ),
                    if (picking) const LinearProgressIndicator(),
                  ],
                ),
              ),
            ),
            if (all.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Keep past papers, slides, quizzes, assignments and lab manuals here. Files are copied to this phone and stay available offline.',
                  textAlign: TextAlign.center,
                ),
              )
            else ...[
              const SizedBox(height: 12),
              LocalSearchField(
                label: 'Search notes and files',
                controller: search,
                onChanged: () => setState(() {}),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: category == null,
                    onSelected: (_) => setState(() => category = null),
                  ),
                  for (final name in categories.keys)
                    if (all.any((e) => e.category == name))
                      ChoiceChip(
                        label: Text(
                          '$name (${all.where((e) => e.category == name).length})',
                        ),
                        selected: category == name,
                        onSelected: (v) =>
                            setState(() => category = v ? name : null),
                      ),
                ],
              ),
              if (visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('No matching materials.'),
                ),
              for (final pinned in [true, false])
                if (visible.any((e) => e.pinned == pinned)) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      pinned ? 'Pinned' : 'Recently edited',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  for (final item in visible)
                    if (item.pinned == pinned)
                      Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.only(
                            left: 12,
                            right: 4,
                          ),
                          leading: Icon(categories[item.category]),
                          title: Text(item.title),
                          subtitle: Text(
                            [
                              item.category,
                              if (item.semester.isNotEmpty) item.semester,
                              if (item.fileName != null) item.fileName!,
                              DateFormat('d MMM')
                                  .format(DateTime.parse(item.updatedAt)),
                            ].join(' · '),
                          ),
                          onTap: () => _action(
                            item,
                            item.filePath == null ? 'edit' : 'open',
                          ),
                          trailing: PopupMenuButton<String>(
                            tooltip: 'Options for ${item.title}',
                            onSelected: (v) => _action(item, v),
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Edit details'),
                              ),
                              PopupMenuItem(
                                value: 'pin',
                                child: Text(item.pinned ? 'Unpin' : 'Pin'),
                              ),
                              const PopupMenuItem(
                                value: 'remove',
                                child: Text('Remove'),
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
            ],
          ],
        );
      },
    );
  }
}

class _MaterialEditor extends StatefulWidget {
  final LibraryRepo repo;
  final int courseId;
  final CourseMaterial? existing;
  final PlatformFile? picked;
  final String? category;
  const _MaterialEditor({
    required this.repo,
    required this.courseId,
    this.existing,
    this.picked,
    this.category,
  });
  @override
  State<_MaterialEditor> createState() => _EditorState();
}

class _EditorState extends State<_MaterialEditor> {
  late final title = TextEditingController(
    text:
        widget.existing?.title ??
        path.basenameWithoutExtension(widget.picked?.name ?? ''),
  );
  late final body = TextEditingController(text: widget.existing?.content);
  late final semester = TextEditingController(text: widget.existing?.semester);
  late String category =
      widget.existing?.category ??
      widget.category ??
      (widget.picked == null ? 'Notes' : 'Lecture slides');
  bool saving = false;
  @override
  void dispose() {
    title.dispose();
    body.dispose();
    semester.dispose();
    super.dispose();
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  Future<void> _save() async {
    if (saving) return;
    if (title.text.trim().isEmpty) {
      _message('Give this material a title.');
      return;
    }
    if (body.text.trim().isEmpty &&
        widget.picked == null &&
        widget.existing?.filePath == null) {
      _message('Write a note before saving.');
      return;
    }
    setState(() => saving = true);
    try {
      final picked = widget.picked;
      final copy = picked == null
          ? null
          : await LibraryFiles.copy(picked.name, picked.readAsByteStream());
      await widget.repo.save(
        courseId: widget.courseId,
        title: title.text,
        category: category,
        semester: semester.text,
        content: body.text,
        existing: widget.existing,
        attachment: copy,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() => saving = false);
        _message('Could not save. Check the file and available space.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.picked?.name ?? widget.existing?.fileName;
    final key = widget.existing?.filePath;
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.existing != null
                ? 'Edit material'
                : name == null
                ? 'New note'
                : 'Add file',
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : _save,
              child: const Text('Save'),
            ),
          ],
        ),
        body: AbsorbPointer(
          absorbing: saving,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (saving) const LinearProgressIndicator(),
              if (name != null)
                ListTile(
                  leading: const Icon(Icons.attach_file),
                  title: Text(name),
                  subtitle: Text(
                    key == null
                        ? 'A private copy will be saved.'
                        : _size(widget.existing!.fileSize ?? 0),
                  ),
                ),
              if (key != null &&
                  [
                    '.jpg',
                    '.jpeg',
                    '.png',
                    '.webp',
                  ].contains(path.extension(key)))
                FutureBuilder<File>(
                  future: LibraryFiles.file(key),
                  builder: (context, snapshot) => snapshot.hasData
                      ? Image.file(
                          snapshot.data!,
                          height: 160,
                          cacheWidth: 640,
                          errorBuilder: (_, e, stack) =>
                              const Text('Preview unavailable.'),
                        )
                      : const SizedBox.shrink(),
                ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('materialTitle'),
                controller: title,
                decoration: const InputDecoration(labelText: 'Title'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: category,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  for (final label in categories.keys)
                    DropdownMenuItem(
                      value: label,
                      child: Text(label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => category = v ?? category),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: semester,
                decoration: const InputDecoration(
                  labelText: 'Semester (optional)',
                  hintText: 'Fall 2025',
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('materialBody'),
                controller: body,
                minLines: 8,
                maxLines: null,
                decoration: InputDecoration(
                  labelText: name == null ? 'Notes' : 'Notes (optional)',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
