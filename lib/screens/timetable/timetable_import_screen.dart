// Guides students through timetable and exam imports (US-4 and US-4b).

import 'package:material_ui/material_ui.dart';

import '../../logic/study_breaks.dart';

import 'package:provider/provider.dart';

import '../../logic/exam_import_mapper.dart';
import '../../logic/exam_sheet_parser.dart';
import '../../logic/import_extras.dart';
import '../../logic/timetable_import_mapper.dart';
import '../../logic/timetable_parser.dart';
import '../../models/course.dart';
import '../../models/task.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/settings_repo.dart';
import '../../repositories/timetable_import_repo.dart';
import '../../services/timetable_import_service.dart';
import '../../utils/constants.dart';

enum TimetableImportMode { timetable, exams }

class TimetableImportScreen extends StatefulWidget {
  final TimetableImportMode? initialMode;

  /// Opens and reads the file. Tests pass a fake that skips the picker.
  final TimetableImportService service;

  const TimetableImportScreen({
    super.key,
    this.initialMode,
    this.service = const TimetableImportService(),
  });

  @override
  State<TimetableImportScreen> createState() => _TimetableImportScreenState();
}

class _TimetableImportScreenState extends State<TimetableImportScreen> {
  CourseRepo? _courseRepo;
  SettingsRepo? _settingsRepo;
  TimetableImportRepo? _importRepo;

  TimetableImportMode? _mode;
  bool _loading = false;
  List<Course> _courses = [];
  List<ParsedTimetableSheet> _timetableSheets = [];
  List<ParsedExamSheet> _examSheets = [];
  ParsedTimetableSheet? _timetableSheet;
  ParsedExamSheet? _examSheet;
  String? _batch;
  final Set<int> _selectedSessions = {};
  final Set<int> _selectedEvents = {};
  final Set<int> _selectedExams = {};
  final Map<String, int?> _courseChoices = {};
  final Map<String, String> _courseNames = {};
  final Map<String, String> _shortNames = {};
  final Map<String, double> _creditHours = {};

  /// Other sections the student also takes classes in (e.g. BS MISC),
  /// shown as their own groups under "Classes from other sections".
  final List<String> _extraBatches = [];

  /// Extra classes saved by the last timetable import, ticked again.
  List<ExtraClass> _savedExtras = [];

  /// True when the timetable came from a CSV file, which loses merged cells.
  bool _fromCsv = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _courseRepo ??= Provider.of<CourseRepo>(context, listen: false);
    _settingsRepo ??= Provider.of<SettingsRepo>(context, listen: false);
    _importRepo ??= Provider.of<TimetableImportRepo>(context, listen: false);
  }

  Future<void> _startImport(TimetableImportMode mode) async {
    setState(() {
      _loading = true;
      _mode = mode;
    });
    try {
      final PickedImportFile? file = await widget.service.pickFile();
      if (file == null) {
        if (mounted) {
          setState(() {
            _loading = false;
            _mode = null;
          });
        }
        return;
      }

      final List<Course> courses = await _courseRepo!.getCourses();
      _savedExtras = decodeExtraClasses(
        await _settingsRepo!.getString(SettingsKeys.importExtraClasses),
      );
      if (mode == TimetableImportMode.timetable) {
        final List<ParsedTimetableSheet> sheets = widget.service
            .parseTimetableFile(fileName: file.name, bytes: file.bytes);
        final String? savedBatch = await _settingsRepo!.getString(
          SettingsKeys.myBatch,
        );
        if (!mounted) {
          return;
        }
        setState(() {
          _fromCsv = file.name.toLowerCase().endsWith('.csv');
          _courses = courses;
          _timetableSheets = sheets;
          _timetableSheet = sheets.first;
          _batch =
              savedBatch != null &&
                  sheets.first.result.batches.contains(savedBatch)
              ? savedBatch
              : sheets.first.result.batches.firstOrNull;
          _loading = false;
        });
        _selectTimetableBatch(_batch);
      } else {
        final List<ParsedExamSheet> sheets = widget.service.parseExamFile(
          fileName: file.name,
          bytes: file.bytes,
        );
        final String? savedBatch = await _settingsRepo!.getString(
          SettingsKeys.myBatch,
        );
        if (!mounted) {
          return;
        }
        setState(() {
          _courses = courses;
          _examSheets = sheets;
          _examSheet = sheets.first;
          _batch = savedBatch;
          _loading = false;
        });
        _selectExamBatch(_batch);
      }
    } on FormatException catch (error) {
      _showError("We couldn't read this file. ${error.message}");
      _resetImport();
    } catch (error) {
      _showError('Import could not be prepared. Please try another file.');
      debugPrint('Could not prepare import: $error');
      _resetImport();
    }
  }

  void _selectTimetableBatch(String? batch) {
    final ParsedTimetableSheet? sheet = _timetableSheet;
    if (sheet == null || batch == null) {
      return;
    }
    setState(() {
      _batch = batch;
      _selectedSessions
        ..clear()
        ..addAll([
          for (int index = 0; index < sheet.result.sessions.length; index++)
            if (batchMatches(sheet.result.sessions[index].batch, batch)) index,
        ]);
      _selectedEvents.clear();
      // Tick the classes from other sections picked last time.
      _extraBatches.clear();
      for (final ExtraClass extra in _savedExtras) {
        for (int index = 0; index < sheet.result.sessions.length; index++) {
          final TimetableSession session = sheet.result.sessions[index];
          if (!batchMatches(session.batch, batch) &&
              matchesExtraClass(session.batch, session.code, extra)) {
            _selectedSessions.add(index);
            if (!_extraBatches.contains(extra.batch)) {
              _extraBatches.add(extra.batch);
            }
          }
        }
      }
      _resetCourseDrafts();
    });
  }

  void _selectExamBatch(String? batch) {
    final ParsedExamSheet? sheet = _examSheet;
    if (sheet == null || batch == null) {
      return;
    }
    final DateTime now = DateTime.now();
    setState(() {
      _batch = batch;
      _selectedExams
        ..clear()
        ..addAll([
          for (int index = 0; index < sheet.result.exams.length; index++)
            if (batchMatches(sheet.result.exams[index].batches, batch) &&
                !_isPast(sheet.result.exams[index], now))
              index,
        ]);
      // Also tick upcoming exams of classes taken in other sections.
      _extraBatches.clear();
      for (final ExtraClass extra in _savedExtras) {
        for (int index = 0; index < sheet.result.exams.length; index++) {
          final ParsedExam exam = sheet.result.exams[index];
          if (!batchMatches(exam.batches, batch) &&
              matchesExtraClass(exam.batches, exam.code, extra)) {
            if (!_isPast(exam, now)) {
              _selectedExams.add(index);
            }
            if (!_extraBatches.contains(extra.batch)) {
              _extraBatches.add(extra.batch);
            }
          }
        }
      }
      _courseChoices.clear();
      for (final ParsedExam exam in sheet.result.exams) {
        final Course? matched = matchExamCourse(exam, _courses);
        _courseChoices[_examKey(exam)] = matched?.id;
      }
    });
  }

  void _resetCourseDrafts() {
    final List<TimetableSession> selected = _selectedSessions
        .map((int index) => _timetableSheet!.result.sessions[index])
        .toList();
    for (final CourseImportSuggestion suggestion in suggestImportedCourses(
      selected,
    )) {
      final Course? matched = _courseForCode(suggestion.code);
      _courseChoices.putIfAbsent(suggestion.code, () => matched?.id);
      _courseNames.putIfAbsent(
        suggestion.code,
        () => matched?.name ?? suggestion.name,
      );
      _shortNames.putIfAbsent(
        suggestion.code,
        () => matched?.shortName ?? suggestion.shortName,
      );
      _creditHours.putIfAbsent(
        suggestion.code,
        () => matched?.creditHours ?? suggestion.creditHours,
      );
    }
  }

  Course? _courseForCode(String code) {
    for (final Course course in _courses) {
      if (normalizeCourseCode(course.code ?? '') == code) {
        return course;
      }
    }
    return null;
  }

  List<String> _timetableBatches() {
    final List<String> batches = _timetableSheet?.result.batches ?? [];
    return batches;
  }

  List<String> _examBatches() {
    final Set<String> batches = {};
    for (final ParsedExam exam in _examSheet?.result.exams ?? []) {
      for (final String batch in exam.batches.split('/')) {
        final String value = batch.trim();
        if (value.isNotEmpty) {
          batches.add(value);
        }
      }
    }
    if (_batch != null) {
      batches.add(_batch!);
    }
    final List<String> result = batches.toList()..sort();
    return result;
  }

  Future<void> _saveTimetable() async {
    final ParsedTimetableSheet? sheet = _timetableSheet;
    final String? batch = _batch;
    if (sheet == null || batch == null) {
      return;
    }
    final List<TimetableSession> sessions = _selectedSessions
        .map((int index) => sheet.result.sessions[index])
        .toList();
    if (sessions.isEmpty) {
      _showError('Select at least one class before importing.');
      return;
    }
    final List<CourseImportSuggestion> suggestions = suggestImportedCourses(
      sessions,
    );
    final List<Course> courses = [];
    for (final CourseImportSuggestion suggestion in suggestions) {
      final String code = suggestion.code;
      final int? courseId = _courseChoices[code];
      final Course? existing = _courseById(courseId);
      final double credits = _creditHours[code] ?? suggestion.creditHours;
      if ((_courseNames[code] ?? suggestion.name).trim().isEmpty ||
          credits <= 0) {
        _showError('Each course needs a name and positive credit hours.');
        return;
      }
      courses.add(
        Course(
          id: existing?.id,
          name: _courseNames[code] ?? suggestion.name,
          shortName: _shortNames[code] ?? suggestion.shortName,
          code: suggestion.code,
          creditHours: credits,
          instructor: existing?.instructor ?? suggestion.instructor,
          room: existing?.room ?? suggestion.room,
          color: existing?.color ?? suggestion.color,
          attendanceRule: existing?.attendanceRule,
          reminderMinutes: existing?.reminderMinutes,
          actualGrade: existing?.actualGrade,
          repeatOldGrade: existing?.repeatOldGrade,
          source: existing?.source ?? sourceImport,
          archived: existing?.archived ?? false,
        ),
      );
    }
    final List<TimetableOtherItem> events = [
      for (final int index in _selectedEvents) sheet.result.otherItems[index],
    ];

    setState(() {
      _loading = true;
    });
    try {
      await _importRepo!.importTimetable(
        batch: batch,
        courses: courses,
        sessions: sessions,
        events: events,
        extraClasses: encodeExtraClasses(_timetableExtras(sheet, batch)),
      );
      // A separate index for the whole sheet, independent of personal classes.
      try {
        final grid = RoomGrid.fromSheet(
          sheet.result,
          sheet.name,
          DateTime.now(),
        );
        await _settingsRepo!.setString(RoomGrid.key, grid.encode());
      } catch (error) {
        debugPrint('Room index unavailable: $error');
      }
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Timetable imported.')));
        Navigator.of(context).pop();
      }
    } catch (error) {
      _showError('Timetable import failed. Your saved data was not changed.');
      debugPrint('Timetable import failed: $error');
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _saveExams() async {
    final ParsedExamSheet? sheet = _examSheet;
    if (sheet == null) {
      return;
    }
    final List<Task> tasks = [];
    for (final int index in _selectedExams) {
      final ParsedExam exam = sheet.result.exams[index];
      final Course? course = _courseById(_courseChoices[_examKey(exam)]);
      if (_courseChoices[_examKey(exam)] != null && course == null) {
        _showError('A selected course is no longer available.');
        return;
      }
      tasks.add(
        importedExamTask(exam, kind: sheet.result.kind, course: course),
      );
    }
    if (tasks.isEmpty) {
      _showError('Select at least one exam before importing.');
      return;
    }

    setState(() {
      _loading = true;
    });
    try {
      await _importRepo!.importExams(tasks);
      await _rememberExamExtras(sheet);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Exams imported.')));
        Navigator.of(context).pop();
      }
    } catch (error) {
      _showError('Exam import failed. Your saved data was not changed.');
      debugPrint('Exam import failed: $error');
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  /// The selected classes from other sections, as "section + code" pairs.
  List<ExtraClass> _timetableExtras(ParsedTimetableSheet sheet, String batch) {
    final List<ExtraClass> extras = [];
    for (final int index in _selectedSessions) {
      final TimetableSession session = sheet.result.sessions[index];
      final String? code = normalizeCourseCode(session.code);
      if (code == null || batchMatches(session.batch, batch)) {
        continue;
      }
      for (final String extraBatch in _extraBatches) {
        if (batchMatches(session.batch, extraBatch)) {
          extras.add(ExtraClass(batch: extraBatch, code: code));
          break;
        }
      }
    }
    return extras;
  }

  /// Adds exams picked from other sections to the saved extras, so the
  /// next exam import ticks them too. Failing here never undoes the import.
  Future<void> _rememberExamExtras(ParsedExamSheet sheet) async {
    final String? batch = _batch;
    if (batch == null) {
      return;
    }
    final List<ExtraClass> extras = List.of(_savedExtras);
    for (final int index in _selectedExams) {
      final ParsedExam exam = sheet.result.exams[index];
      final String? code = normalizeCourseCode(exam.code ?? '');
      if (code == null || batchMatches(exam.batches, batch)) {
        continue;
      }
      for (final String extraBatch in _extraBatches) {
        if (batchMatches(exam.batches, extraBatch)) {
          extras.add(ExtraClass(batch: extraBatch, code: code));
          break;
        }
      }
    }
    try {
      await _settingsRepo!.setString(
        SettingsKeys.importExtraClasses,
        encodeExtraClasses(extras),
      );
    } catch (error) {
      debugPrint('Could not remember extra exams: $error');
    }
  }

  /// Asks which other section to add classes or exams from.
  Future<void> _addExtraSection(List<String> allBatches) async {
    final List<String> taken = [?_batch, ..._extraBatches];
    final List<String> choices = [
      for (final String batch in allBatches)
        if (!taken.any((String other) => _sameSection(batch, other))) batch,
    ];
    final String? picked = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: const Text('Choose a section'),
        children: [
          for (final String batch in choices)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(batch),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(batch),
              ),
            ),
        ],
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _extraBatches.add(picked);
      });
    }
  }

  /// True when two names mean the same section, e.g. "BS MISC" in the
  /// timetable and "Miss." in the date sheet.
  bool _sameSection(String first, String second) {
    return batchMatches(first, second) && batchMatches(second, first);
  }

  /// Removes a section group and unticks everything in it.
  void _removeExtraSection(String extraBatch, bool isTimetable) {
    final String mainBatch = _batch ?? '';
    setState(() {
      _extraBatches.remove(extraBatch);
      if (isTimetable) {
        final List<TimetableSession> sessions =
            _timetableSheet!.result.sessions;
        _selectedSessions.removeWhere(
          (int index) =>
              batchMatches(sessions[index].batch, extraBatch) &&
              !batchMatches(sessions[index].batch, mainBatch),
        );
        _resetCourseDrafts();
      } else {
        final List<ParsedExam> exams = _examSheet!.result.exams;
        _selectedExams.removeWhere(
          (int index) =>
              batchMatches(exams[index].batches, extraBatch) &&
              !batchMatches(exams[index].batches, mainBatch),
        );
      }
    });
  }

  Course? _courseById(int? id) {
    if (id == null) {
      return null;
    }
    for (final Course course in _courses) {
      if (course.id == id) {
        return course;
      }
    }
    return null;
  }

  String _examKey(ParsedExam exam) {
    return '${exam.date}:${exam.start}:${exam.code ?? exam.name}';
  }

  bool _isPast(ParsedExam exam, DateTime now) {
    return DateTime.parse('${exam.date}T${exam.start}:00').isBefore(now);
  }

  void _resetImport() {
    if (!mounted) {
      return;
    }
    setState(() {
      _mode = null;
      _loading = false;
    });
  }

  void _showError(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Import')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _mode == null
          ? _buildModePicker()
          : _buildImportReview(),
    );
  }

  Widget _buildModePicker() {
    final TimetableImportMode? initialMode = widget.initialMode;
    if (initialMode != null) {
      final bool isTimetable = initialMode == TimetableImportMode.timetable;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            isTimetable ? 'Import your class timetable' : 'Import exam dates',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: Icon(
                isTimetable
                    ? Icons.calendar_month_outlined
                    : Icons.event_note_outlined,
              ),
              title: Text(isTimetable ? 'Class timetable' : 'Exam date sheet'),
              subtitle: Text(
                isTimetable
                    ? 'Import weekly classes from Excel or CSV.'
                    : 'Import midterm or final exam dates.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _startImport(initialMode),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'What would you like to import?',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.calendar_month_outlined),
            title: const Text('Class timetable'),
            subtitle: const Text('Import weekly classes from Excel or CSV.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _startImport(TimetableImportMode.timetable),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.event_note_outlined),
            title: const Text('Exam date sheet'),
            subtitle: const Text('Import midterm or final exam dates.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _startImport(TimetableImportMode.exams),
          ),
        ),
      ],
    );
  }

  Widget _buildImportReview() {
    final bool isTimetable = _mode == TimetableImportMode.timetable;
    final List<String> sheets = isTimetable
        ? _timetableSheets
              .map((ParsedTimetableSheet item) => item.name)
              .toList()
        : _examSheets.map((ParsedExamSheet item) => item.name).toList();
    final String selectedSheet = isTimetable
        ? _timetableSheet?.name ?? ''
        : _examSheet?.name ?? '';
    final List<String> batches = isTimetable
        ? _timetableBatches()
        : _examBatches();
    final String? batch = _batch;
    if (sheets.isEmpty) {
      return const Center(child: Text('No import file is ready.'));
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: _buildProgress(isTimetable),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (sheets.length > 1)
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: selectedSheet,
                  decoration: const InputDecoration(labelText: 'Sheet'),
                  items: [
                    for (final String sheet in sheets)
                      DropdownMenuItem(value: sheet, child: Text(sheet)),
                  ],
                  onChanged: (String? value) {
                    if (value == null) {
                      return;
                    }
                    setState(() {
                      if (isTimetable) {
                        _timetableSheet = _timetableSheets.firstWhere(
                          (ParsedTimetableSheet item) => item.name == value,
                        );
                      } else {
                        _examSheet = _examSheets.firstWhere(
                          (ParsedExamSheet item) => item.name == value,
                        );
                      }
                      _batch = null;
                    });
                    if (isTimetable) {
                      final String? nextBatch = _timetableBatches().firstOrNull;
                      _selectTimetableBatch(nextBatch);
                    } else {
                      _selectExamBatch(_examBatches().firstOrNull);
                    }
                  },
                ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: batches.contains(batch) ? batch : null,
                decoration: InputDecoration(
                  labelText: isTimetable ? 'Choose your batch' : 'Your batch',
                ),
                items: [
                  for (final String value in batches)
                    DropdownMenuItem(value: value, child: Text(value)),
                ],
                onChanged: isTimetable
                    ? _selectTimetableBatch
                    : _selectExamBatch,
              ),
              const SizedBox(height: 12),
              if (batch != null)
                isTimetable
                    ? _buildTimetableReview(batch)
                    : _buildExamReview(batch),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: batch == null
                    ? null
                    : isTimetable
                    ? _saveTimetable
                    : _saveExams,
                child: Text(isTimetable ? 'Import timetable' : 'Import exams'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProgress(bool isTimetable) {
    final ready = _batch != null;
    return ListTile(
      leading: Icon(ready ? Icons.fact_check_outlined : Icons.groups_outlined),
      title: Text(ready ? 'Review selected items' : 'Choose your batch'),
      subtitle: Text(
        isTimetable
            ? 'Timetable · ${_timetableSheet?.name ?? ""}'
            : 'Exams · ${_examSheet?.name ?? ""}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildTimetableReview(String batch) {
    final ParsedTimetableSheet sheet = _timetableSheet!;
    final List<int> visibleSessionIndexes = [
      for (int index = 0; index < sheet.result.sessions.length; index++)
        if (batchMatches(sheet.result.sessions[index].batch, batch)) index,
    ];
    final List<int> visibleEventIndexes = [
      for (int index = 0; index < sheet.result.otherItems.length; index++)
        if (!sheet.result.otherItems[index].routine &&
            batchMatches(sheet.result.otherItems[index].batch, batch))
          index,
    ];
    final List<TimetableSession> selected = _selectedSessions
        .map((int index) => sheet.result.sessions[index])
        .toList();
    final List<CourseImportSuggestion> suggestions = suggestImportedCourses(
      selected,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_fromCsv) _buildCsvNote(),
        if (_problemsFor(sheet, batch).isNotEmpty)
          _buildProblems(_problemsFor(sheet, batch)),
        Text('Your classes', style: Theme.of(context).textTheme.titleMedium),
        for (final int index in visibleSessionIndexes)
          _buildSessionTile(index, sheet.result.sessions[index]),
        const SizedBox(height: 16),
        Text(
          'Classes from other sections',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text(
          'Taking a course with another section, such as BS MISC? Add that '
          'section and tick the courses you take there.',
        ),
        for (final String extraBatch in _extraBatches)
          _buildExtraClassGroup(sheet, batch, extraBatch),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _addExtraSection(sheet.result.batches),
          icon: const Icon(Icons.add),
          label: const Text('Add classes from another section'),
        ),
        if (visibleEventIndexes.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Other items (optional reminders)',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final int index in visibleEventIndexes)
            _buildEventTile(index, sheet.result.otherItems[index]),
        ],
        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Review courses',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final CourseImportSuggestion suggestion in suggestions)
            _buildCourseReview(suggestion),
        ],
      ],
    );
  }

  /// One other section: its title, a remove button, and one tick box per
  /// course (ticking it adds all of that course's weekly classes).
  Widget _buildExtraClassGroup(
    ParsedTimetableSheet sheet,
    String mainBatch,
    String extraBatch,
  ) {
    // Indexes of this section's classes, grouped by course code.
    final Map<String, List<int>> byCode = {};
    for (int index = 0; index < sheet.result.sessions.length; index++) {
      final TimetableSession session = sheet.result.sessions[index];
      if (batchMatches(session.batch, extraBatch) &&
          !batchMatches(session.batch, mainBatch)) {
        final String code = normalizeCourseCode(session.code) ?? session.code;
        byCode.putIfAbsent(code, () => []).add(index);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildExtraHeader(extraBatch, isTimetable: true),
        if (byCode.isEmpty) Text('No classes found for $extraBatch.'),
        for (final MapEntry<String, List<int>> course in byCode.entries)
          _buildExtraCourseTile(sheet, course.key, course.value),
      ],
    );
  }

  Widget _buildExtraHeader(String extraBatch, {required bool isTimetable}) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              extraBatch,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          IconButton(
            tooltip: 'Remove $extraBatch',
            onPressed: () => _removeExtraSection(extraBatch, isTimetable),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  Widget _buildExtraCourseTile(
    ParsedTimetableSheet sheet,
    String code,
    List<int> indexes,
  ) {
    final TimetableSession first = sheet.result.sessions[indexes.first];
    final String times = [
      for (final int index in indexes)
        '${_weekdayName(sheet.result.sessions[index].day).substring(0, 3)} '
            '${sheet.result.sessions[index].start}',
    ].join(' · ');
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: indexes.every(_selectedSessions.contains),
      title: Text('$code ${first.name ?? ''}'.trim()),
      subtitle: Text(times),
      onChanged: (bool? value) {
        setState(() {
          if (value == true) {
            _selectedSessions.addAll(indexes);
          } else {
            _selectedSessions.removeAll(indexes);
          }
          _resetCourseDrafts();
        });
      },
    );
  }

  Widget _buildSessionTile(int index, TimetableSession session) {
    final String room = session.room == null ? '' : ' · ${session.room}';
    final String teacher = session.teacher == null
        ? ''
        : ' · ${session.teacher}';
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: _selectedSessions.contains(index),
      title: Text('${session.code} ${session.name ?? ''}'.trim()),
      subtitle: Text(
        '${_weekdayName(session.day)} ${session.start}–${session.end}'
        '$room$teacher',
      ),
      secondary: const Text('imported'),
      onChanged: (bool? value) {
        setState(() {
          if (value == true) {
            _selectedSessions.add(index);
          } else {
            _selectedSessions.remove(index);
          }
          _resetCourseDrafts();
        });
      },
    );
  }

  Widget _buildEventTile(int index, TimetableOtherItem event) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: _selectedEvents.contains(index),
      title: Text(event.text),
      subtitle: Text('${_weekdayName(event.day)} ${event.start}–${event.end}'),
      onChanged: (bool? value) {
        setState(() {
          if (value == true) {
            _selectedEvents.add(index);
          } else {
            _selectedEvents.remove(index);
          }
        });
      },
    );
  }

  Widget _buildCourseReview(CourseImportSuggestion suggestion) {
    final String code = suggestion.code;
    final int? selectedId = _courseChoices[code];
    final List<Course> matchingCourses = _courses
        .where(
          (Course course) =>
              course.id != null &&
              normalizeCourseCode(course.code ?? '') == code,
        )
        .toList();
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(code, style: Theme.of(context).textTheme.titleSmall),
            DropdownButtonFormField<int?>(
              isExpanded: true,
              initialValue:
                  matchingCourses.any(
                    (Course course) => course.id == selectedId,
                  )
                  ? selectedId
                  : null,
              decoration: const InputDecoration(labelText: 'Course'),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Create a new course'),
                ),
                for (final Course course in matchingCourses)
                  DropdownMenuItem<int?>(
                    value: course.id,
                    child: Text(course.name),
                  ),
              ],
              onChanged: (int? value) {
                setState(() {
                  _courseChoices[code] = value;
                  final Course? matched = _courseById(value);
                  _courseNames[code] = matched?.name ?? suggestion.name;
                  _shortNames[code] =
                      matched?.shortName ?? suggestion.shortName;
                  _creditHours[code] =
                      matched?.creditHours ?? suggestion.creditHours;
                });
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: ValueKey<String>('name:$code'),
              initialValue: _courseNames[code] ?? suggestion.name,
              decoration: const InputDecoration(labelText: 'Course name'),
              onChanged: (String value) => _courseNames[code] = value,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: ValueKey<String>('short:$code'),
              initialValue: _shortNames[code] ?? suggestion.shortName,
              decoration: const InputDecoration(labelText: 'Short name'),
              onChanged: (String value) => _shortNames[code] = value,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: ValueKey<String>('credits:$code'),
              initialValue: (_creditHours[code] ?? suggestion.creditHours)
                  .toString(),
              decoration: const InputDecoration(labelText: 'Credit hours'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (String value) {
                final double? parsed = double.tryParse(value);
                if (parsed != null) {
                  _creditHours[code] = parsed;
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  /// The cells we couldn't read in the student's own batch rows and the
  /// other sections they added. A stray mark in someone else's row doesn't
  /// affect this student, so it isn't shown to them.
  List<TimetableParseProblem> _problemsFor(
    ParsedTimetableSheet sheet,
    String batch,
  ) {
    return [
      for (final TimetableParseProblem problem in sheet.result.problems)
        if (problem.batch == null ||
            batchMatches(problem.batch!, batch) ||
            _extraBatches.any(
              (String extra) => batchMatches(problem.batch!, extra),
            ))
          problem,
    ];
  }

  /// CSV files keep a merged cell's text only in its first cell, so a class
  /// shared by several sections may be missing for the others, and a class
  /// merged across two time columns ends one slot early.
  Widget _buildCsvNote() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.info_outline),
        title: const Text(
          'CSV files lose merged cells, so a class shared by several sections '
          'may be missing and a 2-hour class may show as 1 hour. For the full '
          'timetable, import the original .xlsx.',
        ),
      ),
    );
  }

  Widget _buildProblems(List<TimetableParseProblem> problems) {
    return Card(
      color: Theme.of(context).colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "We couldn't read ${problems.length} cells. "
              "They're listed below. You can add those classes by hand.",
            ),
            for (final TimetableParseProblem problem in problems)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${problem.cell}: "${problem.text}" — ${problem.reason}',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildExamReview(String batch) {
    final ParsedExamSheet sheet = _examSheet!;
    final List<int> indexes = [
      for (int index = 0; index < sheet.result.exams.length; index++)
        if (batchMatches(sheet.result.exams[index].batches, batch)) index,
    ];
    final bool hasPastExams = indexes.any(
      (int index) => _isPast(sheet.result.exams[index], DateTime.now()),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${indexes.length} ${sheet.result.kind} exams for $batch',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (hasPastExams)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'These exams have already happened. Import them anyway as a record?',
            ),
          ),
        for (final int index in indexes)
          _buildExamTile(index, sheet.result.exams[index]),
        const SizedBox(height: 16),
        Text(
          'Exams from other sections',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final String extraBatch in _extraBatches) ...[
          _buildExtraHeader(extraBatch, isTimetable: false),
          for (int index = 0; index < sheet.result.exams.length; index++)
            if (batchMatches(sheet.result.exams[index].batches, extraBatch) &&
                !batchMatches(sheet.result.exams[index].batches, batch))
              _buildExamTile(index, sheet.result.exams[index]),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _addExtraSection(_examBatches()),
          icon: const Icon(Icons.add),
          label: const Text('Add exams from another section'),
        ),
      ],
    );
  }

  Widget _buildExamTile(int index, ParsedExam exam) {
    final bool past = _isPast(exam, DateTime.now());
    final String room = exam.room == null ? '' : ' · ${exam.room}';
    final String label = '${exam.name}${exam.lab ? ' (Lab)' : ''}';
    final List<Course> choices = _courses
        .where((Course course) => course.id != null)
        .toList();
    final String key = _examKey(exam);
    final int? selectedId = _courseChoices[key];
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _selectedExams.contains(index),
              title: Text(label),
              subtitle: Text(
                '${exam.date} · ${exam.start}–${exam.end}$room'
                '${past ? ' · Past exam' : ''}',
              ),
              onChanged: (bool? value) {
                setState(() {
                  if (value == true) {
                    _selectedExams.add(index);
                  } else {
                    _selectedExams.remove(index);
                  }
                });
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              isExpanded: true,
              initialValue:
                  choices.any((Course course) => course.id == selectedId)
                  ? selectedId
                  : null,
              decoration: const InputDecoration(labelText: 'Link to course'),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('No linked course'),
                ),
                for (final Course course in choices)
                  DropdownMenuItem<int?>(
                    value: course.id,
                    child: Text(course.name),
                  ),
              ],
              onChanged: (int? value) {
                setState(() {
                  _courseChoices[key] = value;
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  String _weekdayName(int weekday) {
    const List<String> names = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return names[weekday - 1];
  }
}
