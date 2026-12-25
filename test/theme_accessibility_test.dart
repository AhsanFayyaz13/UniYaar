// Check attendance and deadline labels against UniYaar's light and dark surfaces.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uniyaar/utils/theme.dart';

void main() {
  for (final theme in [buildAppTheme(), buildDarkAppTheme()]) {
    testWidgets('Status labels have 4.5:1 contrast in ${theme.brightness}', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(theme: theme, home: const Scaffold()),
      );
      final colors = StatusColors.of(tester.element(find.byType(Scaffold)));
      for (final background in [
        theme.scaffoldBackgroundColor,
        theme.cardTheme.color!,
      ]) {
        for (final color in [colors.success, colors.warning, colors.danger]) {
          final a = background.computeLuminance() + 0.05;
          final b = color.computeLuminance() + 0.05;
          expect(
            a > b ? a / b : b / a,
            greaterThanOrEqualTo(4.5),
            reason: '$color on $background',
          );
        }
      }
    });
  }
}
