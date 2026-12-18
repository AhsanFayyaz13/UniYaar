// Grading scale editor (SPEC §4 screen 18, US-15, §6.3): edit the letters,
// minimum % and grade points, or reset to the IIUI or HEC preset.
// Opened from Settings and from the Grades tab.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/gpa.dart';
import '../../models/grade_row.dart';
import '../../repositories/marks_repo.dart';
import '../../utils/constants.dart';
import '../../utils/format.dart';

/// Text fields for one row of the table while it is being edited.
class _RowFields {
  final TextEditingController letter;
  final TextEditingController minPercent;
  final TextEditingController points;

  _RowFields(String letterText, String minText, String pointsText)
    : letter = TextEditingController(text: letterText),
      minPercent = TextEditingController(text: minText),
      points = TextEditingController(text: pointsText);

  void dispose() {
    letter.dispose();
    minPercent.dispose();
    points.dispose();
  }
}

class GradingScaleScreen extends StatefulWidget {
  const GradingScaleScreen({super.key});

  @override
  State<GradingScaleScreen> createState() => _GradingScaleScreenState();
}

class _GradingScaleScreenState extends State<GradingScaleScreen> {
  MarksRepo? _repo;
  final List<_RowFields> _rows = [];
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_repo == null) {
      _repo = Provider.of<MarksRepo>(context, listen: false);
      _load();
    }
  }

  @override
  void dispose() {
    for (final _RowFields row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final List<GradeRow> scale = await _repo!.getGradeScale();
      if (!mounted) {
        return;
      }
      setState(() {
        _setRows([
          for (final GradeRow row in scale)
            _RowFields(
              row.letter,
              formatNumber(row.minPercent),
              row.points.toStringAsFixed(2),
            ),
        ]);
        _loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = "The grading scale couldn't be loaded.";
        });
      }
    }
  }

  void _setRows(List<_RowFields> rows) {
    final List<_RowFields> old = List<_RowFields>.of(_rows);
    _rows
      ..clear()
      ..addAll(rows);
    _disposeLater(old);
  }

  /// Disposes old text fields after the next frame, once they are off screen.
  void _disposeLater(List<_RowFields> old) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final _RowFields row in old) {
        row.dispose();
      }
    });
  }

  /// Fills the table from a preset. It is saved only when Save is tapped.
  void _resetTo(List<GradePresetRow> preset) {
    setState(() {
      _setRows([
        for (final GradePresetRow row in preset)
          _RowFields(
            row.letter,
            formatNumber(row.minPercent),
            row.points.toStringAsFixed(2),
          ),
      ]);
    });
  }

  /// Reads the text fields. Returns null if a number can't be read.
  List<GradeRow>? _readRows() {
    final List<GradeRow> rows = [];
    for (final _RowFields fields in _rows) {
      final double? min = double.tryParse(fields.minPercent.text.trim());
      final double? points = double.tryParse(fields.points.text.trim());
      if (min == null || points == null) {
        return null;
      }
      rows.add(
        GradeRow(
          letter: fields.letter.text.trim(),
          minPercent: min,
          points: points,
        ),
      );
    }
    return rows;
  }

  Future<void> _save() async {
    final List<GradeRow>? rows = _readRows();
    final String? problem = rows == null
        ? 'Every row needs a number for min % and points.'
        : checkGradeScale(rows);
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
      return;
    }

    setState(() {
      _saving = true;
    });
    try {
      await _repo!.saveGradeScale(rows!);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Grading scale saved.')));
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't save the scale. Try again.")),
      );
    }
  }

  /// Names the preset the table matches, or "Custom".
  String _presetName() {
    final List<GradeRow>? rows = _readRows();
    if (rows == null) {
      return 'Custom';
    }
    if (_matches(rows, iiuiGradeScale)) {
      return iiuiPresetName;
    }
    if (_matches(rows, hecGradeScale)) {
      return hecPresetName;
    }
    return 'Custom';
  }

  bool _matches(List<GradeRow> rows, List<GradePresetRow> preset) {
    if (rows.length != preset.length) {
      return false;
    }
    for (int i = 0; i < rows.length; i++) {
      if (rows[i].letter != preset[i].letter ||
          (rows[i].minPercent - preset[i].minPercent).abs() > 1e-9 ||
          (rows[i].points - preset[i].points).abs() > 1e-9) {
        return false;
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Grading scale')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return Center(child: Text(_loadError!));
    }

    final String preset = _presetName();
    final TextInputFormatter decimals = FilteringTextInputFormatter.allow(
      RegExp(r'[0-9.]'),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.gavel_outlined),
            title: Text(preset),
            subtitle: Text(
              preset == iiuiPresetName
                  ? 'Source: IIUI Academic Regulations for Undergraduate '
                        'Studies (Fall 2023), Ch. 2, Sec. 9, cl. 2. '
                        '$presetDisclaimer'
                  : presetDisclaimer,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: _saving ? null : () => _resetTo(iiuiGradeScale),
              child: const Text('Reset to IIUI'),
            ),
            OutlinedButton(
              onPressed: _saving ? null : () => _resetTo(hecGradeScale),
              child: const Text('Reset to HEC'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Row(
          children: [
            Expanded(child: Text('Letter')),
            SizedBox(width: 8),
            Expanded(child: Text('Min %')),
            SizedBox(width: 8),
            Expanded(child: Text('Points')),
            SizedBox(width: 48),
          ],
        ),
        for (int i = 0; i < _rows.length; i++) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: Key('scaleLetter$i'),
                  controller: _rows[i].letter,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: Key('scaleMin$i'),
                  controller: _rows[i].minPercent,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [decimals],
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: Key('scalePoints$i'),
                  controller: _rows[i].points,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [decimals],
                  onChanged: (_) => setState(() {}),
                ),
              ),
              IconButton(
                tooltip: 'Remove row',
                onPressed: _saving
                    ? null
                    : () {
                        setState(() {
                          _disposeLater([_rows.removeAt(i)]);
                        });
                      },
                icon: const Icon(Icons.remove_circle_outline),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        TextButton.icon(
          onPressed: _saving
              ? null
              : () {
                  setState(() {
                    _rows.add(_RowFields('', '', ''));
                  });
                },
          icon: const Icon(Icons.add),
          label: const Text('Add row'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save scale'),
        ),
      ],
    );
  }
}
