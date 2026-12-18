// Shared helpers for the layout tests: run a screen on a small 320 dp
// phone at a chosen text size and fail if anything overflowed.

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:uniyaar/utils/theme.dart';

/// The screen being checked, so a failure says where the overflow was.
String currentScreen = '';

/// Runs [body] on a 320 × 640 dp screen and fails if anything overflowed.
Future<void> withOverflowCheck(
  WidgetTester tester,
  double textScale,
  Future<void> Function() body,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.reset);

  final List<String> overflows = [];
  final FlutterExceptionHandler? previous = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    final String message = details.exceptionAsString();
    if (message.contains('overflowed') || message.contains('consumes')) {
      // Say which screen and widget overflowed, to make fixing it quick.
      overflows.add(
        '[$currentScreen] '
        '$message\n${details.informationCollector?.call().join('\n')}',
      );
    } else {
      previous?.call(details);
    }
  };
  try {
    await body();
  } finally {
    FlutterError.onError = previous;
  }
  expect(overflows, isEmpty, reason: overflows.join('\n\n'));
}

/// Drags the main vertical list up a few times so every card gets built.
Future<void> scrollThrough(WidgetTester tester) async {
  for (int step = 0; step < 12; step++) {
    final Finder lists = find.byWidgetPredicate(
      (Widget widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );
    if (lists.hitTestable().evaluate().isEmpty) {
      return;
    }
    await tester.drag(lists.hitTestable().first, const Offset(0, -250));
    await tester.pumpAndSettle();
  }
}

Widget testApp(double textScale, Brightness brightness, Widget home) {
  return MaterialApp(
    theme: buildAppTheme(),
    darkTheme: buildDarkAppTheme(),
    themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    builder: (BuildContext context, Widget? child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: home,
  );
}
