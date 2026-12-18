// Small grey tag that says where a piece of data came from (SPEC §11 source
// badges): "auto" (attendance), "imported" (slot, course or exam) and
// "Classroom" (task, with the Classroom icon). Used on Today, Tasks and
// Course detail.

import 'package:material_ui/material_ui.dart';

import '../utils/constants.dart';

class SourceBadge extends StatelessWidget {
  final String label;
  final IconData? icon;

  const SourceBadge({super.key, required this.label, this.icon});

  /// Returns the badge for a `source` column value, or null for data the
  /// student typed in themselves (no badge needed).
  static SourceBadge? forSource(String? source) {
    if (source == sourceAuto) {
      return const SourceBadge(label: 'auto');
    }
    if (source == sourceImport) {
      return const SourceBadge(label: 'imported');
    }
    if (source == sourceClassroom) {
      return const SourceBadge(label: 'Classroom', icon: Icons.school_outlined);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextStyle? style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: colors.onSurfaceVariant);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: colors.onSurfaceVariant),
            const SizedBox(width: 3),
          ],
          Flexible(child: Text(label, style: style)),
        ],
      ),
    );
  }
}
