// Grades tab (SPEC §4 screen 12, US-15, §6.3): each course's % and letter,
// actual grades (including W and I), projected and actual GPA, projected CGPA
// with previous semesters, and the IIUI probation notice. Tapping a course
// opens its Marks tab (What do I need?); the edit button sets the actual grade.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/gpa.dart';
import '../../logic/grades.dart';
import '../../models/component.dart';
import '../../models/course.dart';
import '../../models/grade_row.dart';
import '../../models/mark.dart';
import '../../models/prev_semester.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/marks_repo.dart';
import '../../utils/format.dart';
import '../../utils/theme.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_state.dart';
import '../../widgets/section_header.dart';
import '../courses/course_detail_screen.dart';
import '../settings/grading_scale_screen.dart';
import 'prev_semester_sheet.dart';

/// One course row on the Grades screen.
class _CourseGrade {
  final Course course;

  /// Current % from the marks, or null with no marks yet.
  final double? currentPercent;

  const _CourseGrade(this.course, this.currentPercent);
}

/// Everything the Grades screen shows, loaded together.
class _GradesData {
  final List<_CourseGrade> courses;
  final List<GradeRow> scale;
  final List<PrevSemester> prevSemesters;

  const _GradesData(this.courses, this.scale, this.prevSemesters);
}

/// SPEC §12 probation notice, word for word ({x} = CGPA with 2 decimals).
String probationNotice(ProbationLevel level, double cgpa) {
  final String x = cgpa.toStringAsFixed(2);
  if (level == ProbationLevel.cancellation) {
    return 'Projected CGPA $x is below 1.00. Under IIUI rules, admission can be '
        'cancelled at this level. Talk to your advisor now.';
  }
  return 'Projected CGPA $x is below 2.00. Under IIUI rules this is the '
      'probation range, and the degree needs a CGPA of 2.00. Talk to your advisor.';
}

class GradesScreen extends StatefulWidget {
  const GradesScreen({super.key});

  @override
  State<GradesScreen> createState() => _GradesScreenState();
}

class _GradesScreenState extends State<GradesScreen> {
  MarksRepo? _marksRepo;
  CourseRepo? _courseRepo;
  Future<_GradesData>? _dataFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dataFuture == null) {
      _marksRepo = Provider.of<MarksRepo>(context, listen: false);
      _courseRepo = Provider.of<CourseRepo>(context, listen: false);
      _dataFuture = _load();
    }
  }

  Future<_GradesData> _load() async {
    final List<Course> courses = await _courseRepo!.getCourses();
    final List<_CourseGrade> rows = [];
    for (final Course course in courses) {
      final int courseId = course.id!;
      final List<Component> components = await _marksRepo!.getComponents(
        courseId,
      );
      final List<Mark> marks = await _marksRepo!.getMarksForCourse(courseId);
      final MarksSummary summary = summarizeMarks(components, marks);
      rows.add(_CourseGrade(course, summary.currentPercent));
    }
    final List<GradeRow> scale = await _marksRepo!.getGradeScale();
    final List<PrevSemester> prev = await _marksRepo!.getPrevSemesters();
    return _GradesData(rows, scale, prev);
  }

  Future<void> _reload() async {
    final Future<_GradesData> future = _load();
    setState(() {
      _dataFuture = future;
    });
    await future;
  }

  /// Try again after an error. The FutureBuilder shows a new error if it
  /// fails again, so the error isn't thrown any further.
  Future<void> _retry() async {
    try {
      await _reload();
    } catch (_) {
      // Shown by the FutureBuilder.
    }
  }

  Future<void> _openScaleEditor() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const GradingScaleScreen(),
      ),
    );
    if (mounted) {
      await _reload();
    }
  }

  Future<void> _openPrevSemester({PrevSemester? semester}) async {
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => PrevSemesterSheet(semester: semester),
    );
    if (saved == true && mounted) {
      await _reload();
    }
  }

  /// Opens the course on its Marks tab, where the student adds marks and
  /// opens What do I need?. Reloads afterwards so new marks show in the GPA.
  Future<void> _openCourseMarks(
    Course course, {
    int tab = CourseDetailScreen.marksTab,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            CourseDetailScreen(course: course, initialTab: tab),
      ),
    );
    if (mounted) {
      await _retry();
    }
  }

  /// Lets the student set the actual grade, W, I, or go back to the projection.
  Future<void> _chooseActualGrade(Course course, List<GradeRow> scale) async {
    // An empty string means "no actual grade yet" (null can't be told apart
    // from closing the dialog).
    final String? choice = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: Text('Actual grade · ${course.displayName}'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(''),
            child: const Text('No grade yet (use my marks)'),
          ),
          for (final GradeRow row in scale)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(row.letter),
              child: Text('${row.letter} (${row.points.toStringAsFixed(2)})'),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop('W'),
            child: const Text('W: withdrawn (not in GPA)'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop('I'),
            child: const Text('I: incomplete (not in GPA)'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) {
      return;
    }
    try {
      await _marksRepo!.setActualGrade(
        course.id!,
        choice.isEmpty ? null : choice,
      );
      if (mounted) {
        await _reload();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't save the grade. Try again.")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Grades'),
        actions: [
          IconButton(
            tooltip: 'Grading scale',
            onPressed: _openScaleEditor,
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: FutureBuilder<_GradesData>(
        future: _dataFuture,
        builder: (BuildContext context, AsyncSnapshot<_GradesData> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || snapshot.data == null) {
            debugPrint('Grades could not be loaded: ${snapshot.error}');
            return ErrorState(
              title: "Grades couldn't be loaded.",
              onRetry: _retry,
            );
          }
          return RefreshIndicator(
            onRefresh: _reload,
            child: _buildContent(snapshot.data!),
          );
        },
      ),
    );
  }

  Widget _buildContent(_GradesData data) {
    if (data.courses.isEmpty && data.prevSemesters.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 80),
          const EmptyState(
            title: 'No courses yet',
            message: 'Add courses and marks to see your GPA and CGPA.',
          ),
          Center(
            child: TextButton(
              onPressed: () => _openPrevSemester(),
              child: const Text('Add previous semester'),
            ),
          ),
        ],
      );
    }

    // Projected: actual grade if entered, otherwise the letter of the current %.
    // Actual: only courses with an actual grade.
    final List<GpaCourse> projected = [];
    final List<GpaCourse> actual = [];
    bool anyUncounted = false;
    for (final _CourseGrade row in data.courses) {
      final double? points = gradePointsFor(
        actualGrade: row.course.actualGrade,
        currentPercent: row.currentPercent,
        scale: data.scale,
      );
      projected.add(GpaCourse(credits: row.course.creditHours, points: points));
      if (row.course.actualGrade != null) {
        actual.add(GpaCourse(credits: row.course.creditHours, points: points));
      }
      if (row.course.actualGrade == null && row.currentPercent == null) {
        anyUncounted = true;
      }
    }
    final GpaResult projectedResult = gpaOf(projected);
    final GpaResult actualResult = gpaOf(actual);
    final GpaResult previous = previousTotals(data.prevSemesters);
    final double? cgpa = cgpaOf(previous, projectedResult);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _buildGpaCard(projectedResult, actualResult, cgpa),
        if (cgpa != null && probationLevel(cgpa) != ProbationLevel.none)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: Icon(
                Icons.warning_amber_outlined,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(probationNotice(probationLevel(cgpa), cgpa)),
            ),
          ),
        SectionHeader(
          title: 'This semester',
          actionLabel:
              data.courses.any(
                (row) =>
                    row.course.actualGrade == null &&
                    row.course.creditHours > 0,
              )
              ? 'What if?'
              : null,
          onAction: () => Navigator.of(
            context,
          ).push<void>(MaterialPageRoute(builder: (_) => _GradePreview(data))),
        ),
        if (data.courses.isEmpty)
          const Card(child: ListTile(title: Text('No courses this semester.'))),
        for (final _CourseGrade row in data.courses)
          _buildCourseTile(row, data.scale),
        if (anyUncounted)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              "Courses without marks aren't counted yet.",
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        SectionHeader(
          title: 'Previous semesters',
          actionLabel: 'Add',
          onAction: () => _openPrevSemester(),
        ),
        if (data.prevSemesters.isEmpty)
          const Card(
            child: ListTile(
              title: Text('None added'),
              subtitle: Text(
                'Add past semesters, or your CGPA and credits from your '
                'transcript, to see your CGPA.',
              ),
            ),
          ),
        for (final PrevSemester semester in data.prevSemesters)
          Card(
            child: ListTile(
              title: Text(semester.name),
              subtitle: Text(
                'GPA ${semester.gpa.toStringAsFixed(2)} · '
                '${formatNumber(semester.creditHours)} credits',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _openPrevSemester(semester: semester),
            ),
          ),
      ],
    );
  }

  /// The GPA summary at the top, in the app's main colour so it stands out.
  Widget _buildGpaCard(GpaResult projected, GpaResult actual, double? cgpa) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    String show(double? value) =>
        value == null ? '–' : value.toStringAsFixed(2);
    return Card(
      color: colors.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(appCornerRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
        child: Row(
          children: [
            _stat('Projected GPA', show(projected.gpa)),
            _stat('Actual GPA', show(actual.gpa)),
            _stat('Projected CGPA', show(cgpa)),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    final Color textColor = Theme.of(context).colorScheme.onPrimaryContainer;
    return Expanded(
      child: Column(
        children: [
          // The number stays on one line and shrinks if there's no room.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(color: textColor, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: textColor),
          ),
        ],
      ),
    );
  }

  Widget _buildCourseTile(_CourseGrade row, List<GradeRow> scale) {
    final Course course = row.course;
    final String credits = '${formatNumber(course.creditHours)} cr';
    String detail;
    String badge;
    final String? actualGrade = course.actualGrade;
    if (actualGrade != null) {
      badge = actualGrade;
      detail = gradesLeftOut.contains(actualGrade)
          ? 'Actual grade $actualGrade · not in GPA'
          : 'Actual grade';
    } else if (row.currentPercent != null) {
      final GradeRow? letter = letterFor(row.currentPercent!, scale);
      badge = letter?.letter ?? '–';
      detail = '${formatPercent(row.currentPercent!)} · projected';
    } else {
      badge = '–';
      detail = 'No marks yet';
    }
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Color(course.color),
          foregroundColor: Colors.white,
          child: Text(badge),
        ),
        title: Text(course.displayName),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$detail · $credits'),
            TextButton.icon(
              onPressed: () =>
                  _openCourseMarks(course, tab: CourseDetailScreen.libraryTab),
              icon: const Icon(Icons.folder_outlined, size: 18),
              label: const Text('Study materials'),
            ),
          ],
        ),
        trailing: IconButton(
          tooltip: 'Set actual grade',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => _chooseActualGrade(course, scale),
        ),
        onTap: () => _openCourseMarks(course),
      ),
    );
  }
}

// All changes live on this route. Closing it discards the scenario.
class _GradePreview extends StatefulWidget {
  const _GradePreview(this.data);
  final _GradesData data;

  @override
  State<_GradePreview> createState() => _GradePreviewState();
}

class _GradePreviewState extends State<_GradePreview> {
  final Map<_CourseGrade, String> _choices = {};

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final current = gpaOf([
      for (final row in data.courses)
        GpaCourse(
          credits: row.course.creditHours,
          points: gradePointsFor(
            actualGrade: row.course.actualGrade ?? _choices[row],
            currentPercent: row.currentPercent,
            scale: data.scale,
          ),
        ),
    ]);
    final cgpa = cgpaOf(previousTotals(data.prevSemesters), current);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('What if?'),
        actions: [
          TextButton(
            onPressed: _choices.isEmpty ? null : () => setState(_choices.clear),
            child: const Text('Reset'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: theme.colorScheme.primaryContainer,
              child: DefaultTextStyle(
                style: theme.textTheme.titleLarge!.copyWith(
                  color: theme.colorScheme.onPrimaryContainer,
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceAround,
                  spacing: 12,
                  children: [
                    Text('GPA ${current.gpa?.toStringAsFixed(2) ?? "–"}'),
                    Text('CGPA ${cgpa?.toStringAsFixed(2) ?? "–"}'),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Try a final grade for each course. Tap it again to use current marks. Your saved grades stay the same.',
                  ),
                  const SizedBox(height: 12),
                  for (final row in data.courses)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row.course.displayName,
                              style: theme.textTheme.titleMedium,
                            ),
                            if (row.course.creditHours <= 0)
                              const Text('No GPA credits')
                            else if (row.course.actualGrade != null)
                              Text('Recorded grade · ${row.course.actualGrade}')
                            else ...[
                              Text(
                                '${row.course.creditHours} credits · ${row.currentPercent == null ? "No marks yet" : "${row.currentPercent!.toStringAsFixed(1)}% so far"}',
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                children: [
                                  for (final grade in data.scale)
                                    ChoiceChip(
                                      label: Text(grade.letter),
                                      selected: _choices[row] == grade.letter,
                                      onSelected: (selected) => setState(() {
                                        if (selected) {
                                          _choices[row] = grade.letter;
                                        } else {
                                          _choices.remove(row);
                                        }
                                      }),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
