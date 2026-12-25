// The Classroom record of one or more Classroom classes (course Classroom
// tab, and the page of a Classroom-only class): Coursework with its status
// (Turned in, Returned 18/20, Missing, Assigned, Turned in late), Materials
// and Announcements. Everything is read from this phone; files and links
// open in Classroom or Drive (SPEC §6.9 v2).

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'local_search_field.dart';

import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logic/classroom_items.dart';
import '../models/classroom_item.dart';
import '../models/component.dart';
import '../models/mark.dart';
import '../repositories/classroom_repo.dart';
import '../repositories/marks_repo.dart';
import '../screens/grades/add_marks_sheet.dart';

class ClassroomItemsView extends StatefulWidget {
  final List<String> classroomCourseIds;
  final ClassroomRepo classroomRepo;

  /// The app course, when shown on a course page: returned grades can then
  /// be added to its Marks (US-18).
  final int? courseId;

  const ClassroomItemsView({
    super.key,
    required this.classroomCourseIds,
    required this.classroomRepo,
    this.courseId,
  });

  @override
  State<ClassroomItemsView> createState() => _ClassroomItemsViewState();
}

class _ClassroomItemsViewState extends State<ClassroomItemsView> {
  static const Map<String, String> _sectionNames = {
    'work': 'Coursework',
    'material': 'Materials',
    'announcement': 'Announcements',
  };

  late Future<List<ClassroomItem>> _itemsFuture;
  String _section = 'work';
  final _search = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _itemsFuture = _load();
  }

  Future<List<ClassroomItem>> _load() async {
    final List<ClassroomItem> items = [];
    for (final String id in widget.classroomCourseIds) {
      items.addAll(await widget.classroomRepo.getItems(id));
    }
    return items;
  }

  Future<void> _open(String link) async {
    final Uri? uri = Uri.tryParse(link);
    bool opened = false;
    if (uri != null) {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (error) {
        debugPrint('Could not open a Classroom link: $error');
      }
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Couldn't open this link.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ClassroomItem>>(
      future: _itemsFuture,
      builder: (BuildContext context, AsyncSnapshot<List<ClassroomItem>> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          debugPrint('Could not load Classroom items: ${snapshot.error}');
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text("Couldn't load the Classroom record. Try again."),
            ),
          );
        }
        final List<ClassroomItem> all = snapshot.data ?? [];
        final query = _search.text.trim().toLowerCase();
        final filtered = all.where(
          (item) =>
              item.title.toLowerCase().contains(query) ||
              (item.description?.toLowerCase().contains(query) ?? false),
        );
        final List<ClassroomItem> shown = filtered
            .where((ClassroomItem item) => item.kind == _section)
            .toList();
        if (_section == 'work') {
          _sortWork(shown);
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (_searching)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: LocalSearchField(
                  label: 'Search Classroom',
                  controller: _search,
                  onChanged: () => setState(() {}),
                ),
              ),
            // Chips wrap onto a second line with large text.
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final MapEntry<String, String> section
                    in _sectionNames.entries)
                  ChoiceChip(
                    label: Text(
                      '${section.value} '
                      '(${filtered.where((ClassroomItem item) => item.kind == section.key).length})',
                    ),
                    selected: _section == section.key,
                    onSelected: (_) => setState(() => _section = section.key),
                  ),
                if (all.isNotEmpty)
                  IconButton(
                    tooltip: _searching ? 'Close search' : 'Search Classroom',
                    icon: Icon(_searching ? Icons.close : Icons.search),
                    onPressed: () => setState(() {
                      _searching = !_searching;
                      _search.clear();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_section == 'work' && shown.isNotEmpty)
              _buildWorkSummary(shown),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  all.isEmpty
                      ? 'Nothing synced from Classroom yet. Tap Sync now in '
                            'More → Google Classroom.'
                      : query.isNotEmpty
                      ? 'No matches in this section.'
                      : 'No ${_sectionNames[_section]!.toLowerCase()} here.',
                  textAlign: TextAlign.center,
                ),
              ),
            for (final ClassroomItem item in shown) _buildItem(item),
          ],
        );
      },
    );
  }

  /// Newest due date first; work without a due date at the end.
  void _sortWork(List<ClassroomItem> items) {
    items.sort((ClassroomItem a, ClassroomItem b) {
      if (a.dueAt == null && b.dueAt == null) {
        return 0;
      }
      if (a.dueAt == null) {
        return 1;
      }
      if (b.dueAt == null) {
        return -1;
      }
      return b.dueAt!.compareTo(a.dueAt!);
    });
  }

  /// e.g. "4 turned in · 1 missing · 2 assigned".
  Widget _buildWorkSummary(List<ClassroomItem> work) {
    final DateTime now = DateTime.now();
    int done = 0;
    int missing = 0;
    int assigned = 0;
    for (final ClassroomItem item in work) {
      final ClassroomWorkStatus status = classroomWorkStatus(item, now);
      if (status == ClassroomWorkStatus.missing) {
        missing++;
      } else if (status == ClassroomWorkStatus.assigned) {
        assigned++;
      } else {
        done++;
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        '$done turned in · $missing missing · $assigned assigned',
        style: Theme.of(context).textTheme.titleSmall,
      ),
    );
  }

  Widget _buildItem(ClassroomItem item) {
    final List<String> details = [];
    if (item.kind == 'work') {
      final DateTime? due = item.dueAt == null
          ? null
          : DateTime.tryParse(item.dueAt!);
      details.add(
        due == null
            ? 'No due date'
            : 'Due ${DateFormat('EEE d MMM, HH:mm').format(due)}',
      );
    } else {
      final DateTime? posted = item.postedAt == null
          ? null
          : DateTime.tryParse(item.postedAt!);
      if (posted != null) {
        details.add('Posted ${DateFormat('EEE d MMM').format(posted)}');
      }
    }
    final int files = decodeAttachments(item.attachments).length;
    if (files > 0) {
      details.add(files == 1 ? '1 attachment' : '$files attachments');
    }

    return Card(
      child: ListTile(
        title: Text(item.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (details.isNotEmpty) Text(details.join(' · ')),
            if (item.kind == 'work') ...[
              const SizedBox(height: 6),
              _buildStatus(item),
            ],
          ],
        ),
        onTap: () => _showDetails(item),
      ),
    );
  }

  Widget _buildStatus(ClassroomItem item) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final ClassroomWorkStatus status = classroomWorkStatus(
      item,
      DateTime.now(),
    );
    Color background = colors.secondaryContainer;
    Color foreground = colors.onSecondaryContainer;
    if (status == ClassroomWorkStatus.missing) {
      background = colors.errorContainer;
      foreground = colors.onErrorContainer;
    } else if (status == ClassroomWorkStatus.returned ||
        status == ClassroomWorkStatus.turnedIn ||
        status == ClassroomWorkStatus.turnedInLate) {
      background = colors.primaryContainer;
      foreground = colors.onPrimaryContainer;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        classroomWorkStatusLabel(item, DateTime.now()),
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: foreground),
      ),
    );
  }

  bool _canAddToMarks(ClassroomItem item) {
    return widget.courseId != null &&
        item.state == 'RETURNED' &&
        item.grade != null &&
        item.maxPoints != null &&
        item.maxPoints! > 0;
  }

  /// US-18: opens Add marks filled with the returned grade, in the component
  /// that fits (e.g. Quizzes for "Quiz 2"). The student checks and saves.
  Future<void> _addToMarks(ClassroomItem item) async {
    List<Component> components = [];
    try {
      components = await context.read<MarksRepo>().getComponents(
        widget.courseId!,
      );
    } catch (error) {
      debugPrint('Could not load marks components: $error');
    }
    if (!mounted) {
      return;
    }
    if (components.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Add a marks component (e.g. Quizzes) in the Marks tab first.',
          ),
        ),
      );
      return;
    }
    final int componentId =
        suggestedComponentId(item, components) ?? components.first.id!;
    final DateTime today = DateTime.now();
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => AddMarksSheet(
        components: components,
        mark: Mark(
          componentId: componentId,
          title: item.title,
          obtained: item.grade!,
          total: item.maxPoints!,
          date:
              '${today.year.toString().padLeft(4, '0')}-'
              '${today.month.toString().padLeft(2, '0')}-'
              '${today.day.toString().padLeft(2, '0')}',
        ),
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Added to Marks.')));
    }
  }

  /// The full text, the attached files and Open in Classroom.
  Future<void> _showDetails(ClassroomItem item) async {
    final List<ClassroomAttachment> attachments = decodeAttachments(
      item.attachments,
    );
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) {
        final ThemeData theme = Theme.of(context);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.8,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                Text(item.title, style: theme.textTheme.titleLarge),
                if (item.kind == 'work') ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _buildStatus(item),
                  ),
                ],
                if (item.description != null) ...[
                  const SizedBox(height: 12),
                  SelectableText(item.description!),
                ],
                for (final ClassroomAttachment attachment in attachments)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton.icon(
                      onPressed: () => _open(attachment.url),
                      icon: const Icon(Icons.attach_file),
                      label: Text(
                        attachment.title,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                if (_canAddToMarks(item)) ...[
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      _addToMarks(item);
                    },
                    icon: const Icon(Icons.grade_outlined),
                    label: Text(
                      'Add ${formatPoints(item.grade!)}/'
                      '${formatPoints(item.maxPoints!)} to Marks',
                    ),
                  ),
                ],
                if (item.link != null) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _open(item.link!),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Open in Classroom'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
