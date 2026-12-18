// Marks tab in Course detail (SPEC §4 screen 4, US-15): shows the course's
// components with their marks, the current % and letter, and lets the student
// add marks or change the components (e.g. split Sessional into Quizzes + Assignments).

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/gpa.dart';
import '../../logic/grades.dart';
import '../../models/component.dart';
import '../../models/grade_row.dart';
import '../../models/mark.dart';
import '../../repositories/marks_repo.dart';
import '../../utils/format.dart';
import 'add_marks_sheet.dart';
import 'component_form_sheet.dart';
import 'what_do_i_need_screen.dart';

/// Everything the Marks tab shows, loaded together.
class _MarksData {
  final List<Component> components;
  final List<Mark> marks;
  final List<GradeRow> scale;

  const _MarksData(this.components, this.marks, this.scale);
}

class MarksTab extends StatefulWidget {
  final int courseId;
  final String courseName;

  const MarksTab({super.key, required this.courseId, required this.courseName});

  @override
  State<MarksTab> createState() => _MarksTabState();
}

class _MarksTabState extends State<MarksTab> {
  MarksRepo? _repo;
  Future<_MarksData>? _dataFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dataFuture == null) {
      _repo = Provider.of<MarksRepo>(context, listen: false);
      _dataFuture = _load();
    }
  }

  Future<_MarksData> _load() async {
    // New courses start with the IIUI split: Sessional 25 · Mid 25 · Final 50.
    await _repo!.ensureDefaultComponents(widget.courseId);
    final List<Component> components = await _repo!.getComponents(
      widget.courseId,
    );
    final List<Mark> marks = await _repo!.getMarksForCourse(widget.courseId);
    final List<GradeRow> scale = await _repo!.getGradeScale();
    return _MarksData(components, marks, scale);
  }

  void _reload() {
    setState(() {
      _dataFuture = _load();
    });
  }

  Future<void> _openMarkSheet(
    List<Component> components, {
    Mark? mark,
    int? componentId,
  }) async {
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => AddMarksSheet(
        components: components,
        mark: mark,
        componentId: componentId,
      ),
    );
    if (saved == true && mounted) {
      _reload();
    }
  }

  Future<void> _openComponentSheet({
    Component? component,
    int nextSort = 0,
  }) async {
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => ComponentFormSheet(
        courseId: widget.courseId,
        component: component,
        nextSort: nextSort,
      ),
    );
    if (saved == true && mounted) {
      _reload();
    }
  }

  void _openWhatDoINeed(_MarksData data) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => WhatDoINeedScreen(
          courseName: widget.courseName,
          components: data.components,
          marks: data.marks,
          scale: data.scale,
        ),
      ),
    );
  }

  Future<void> _deleteMark(Mark mark) async {
    try {
      await _repo!.deleteMark(mark.id!);
      if (mounted) {
        _reload();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't delete these marks.")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_MarksData>(
      future: _dataFuture,
      builder: (BuildContext context, AsyncSnapshot<_MarksData> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || snapshot.data == null) {
          return _buildError();
        }
        return _buildContent(snapshot.data!);
      },
    );
  }

  Widget _buildContent(_MarksData data) {
    final MarksSummary summary = summarizeMarks(data.components, data.marks);
    final double weights = totalWeight(data.components);
    final bool weightsOk = (weights - 100).abs() < 1e-9;
    int nextSort = 0;
    for (final Component component in data.components) {
      if (component.sort >= nextSort) {
        nextSort = component.sort + 1;
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        _buildSummaryCard(summary, data.scale),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: data.components.isEmpty
              ? null
              : () => _openWhatDoINeed(data),
          icon: const Icon(Icons.calculate_outlined),
          label: const Text('What do I need?'),
        ),
        if (!weightsOk)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.warning_amber_outlined),
              title: Text(
                'Weights add up to ${formatNumber(weights)}%, not 100%.',
              ),
              subtitle: const Text('Edit the components so they total 100%.'),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                'Components',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              onPressed: () => _openComponentSheet(nextSort: nextSort),
              icon: const Icon(Icons.add),
              label: const Text('Component'),
            ),
          ],
        ),
        for (final Component component in data.components)
          _buildComponentCard(component, data),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: data.components.isEmpty
              ? null
              : () => _openMarkSheet(data.components),
          icon: const Icon(Icons.add),
          label: const Text('Add marks'),
        ),
      ],
    );
  }

  Widget _buildSummaryCard(MarksSummary summary, List<GradeRow> scale) {
    final double? current = summary.currentPercent;
    if (current == null) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.grade_outlined),
          title: Text('No marks yet'),
          subtitle: Text('Add your quiz, assignment or mid marks.'),
        ),
      );
    }

    final GradeRow? letter = letterFor(current, scale);
    final bool failing = letter != null && letter.points <= 0;
    final Color letterColor = failing
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: letterColor,
          foregroundColor: Colors.white,
          child: Text(letter?.letter ?? '–'),
        ),
        title: Text('Current ${formatPercent(current)}'),
        subtitle: Text(
          '${formatNumber(summary.earned)} earned from '
          '${formatNumber(summary.doneWeight)}% marked so far'
          '${letter == null ? '' : ' · ${letter.points.toStringAsFixed(2)} points'}',
        ),
      ),
    );
  }

  Widget _buildComponentCard(Component component, _MarksData data) {
    final List<Mark> marks = [];
    for (final Mark mark in data.marks) {
      if (mark.componentId == component.id) {
        marks.add(mark);
      }
    }
    final double? average = componentAverage(marks);
    final String plannedText = component.plannedTotal == null
        ? ''
        : ' · out of ${formatNumber(component.plannedTotal!)}';
    final String averageText = average == null
        ? 'No marks yet'
        : 'Average ${formatPercent(average * 100)}';

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(
              '${component.name} · ${formatNumber(component.weight)}%',
            ),
            subtitle: Text('$averageText$plannedText'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Add marks to ${component.name}',
                  onPressed: () => _openMarkSheet(
                    data.components,
                    componentId: component.id,
                  ),
                  icon: const Icon(Icons.add_circle_outline),
                ),
                IconButton(
                  tooltip: 'Edit ${component.name}',
                  onPressed: () => _openComponentSheet(component: component),
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
          ),
          for (final Mark mark in marks)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 32, right: 8),
              title: Text(mark.title),
              subtitle: mark.date == null ? null : Text(mark.date!),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${formatNumber(mark.obtained)}/${formatNumber(mark.total)}',
                  ),
                  IconButton(
                    tooltip: 'Delete ${mark.title}',
                    onPressed: () => _deleteMark(mark),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
              onTap: () => _openMarkSheet(data.components, mark: mark),
            ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text("Marks couldn't be loaded."),
            const SizedBox(height: 16),
            FilledButton(onPressed: _reload, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
