// The main screen with the bottom NavigationBar and its 5 tabs:
// Today · Courses · Tasks · Grades · More (SPEC §4 navigation).

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import 'courses/courses_screen.dart';
import 'grades/grades_screen.dart';
import 'more/more_screen.dart';
import 'tasks/tasks_screen.dart';
import 'today/today_screen.dart';
import '../services/notification_service.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  int _todayRefreshKey = 0;
  NotificationService? _notificationService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _notificationService = context.read<NotificationService>();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_rescheduleNotifications());
    }
  }

  Future<void> _rescheduleNotifications() async {
    try {
      await _notificationService?.rescheduleAll();
    } on DatabaseException catch (error) {
      debugPrint('Could not refresh bus reminders after resume: $error');
    } on PlatformException catch (error) {
      debugPrint('Could not refresh bus reminders after resume: $error');
    } on StateError catch (error) {
      debugPrint('Could not refresh bus reminders after resume: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack keeps each tab's state when switching tabs.
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          TodayScreen(key: ValueKey<int>(_todayRefreshKey)),
          const CoursesScreen(),
          const TasksScreen(),
          const GradesScreen(),
          const MoreScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (int index) {
          setState(() {
            if (index == 0 && _selectedIndex != 0) {
              _todayRefreshKey++;
            }
            _selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.school_outlined),
            selectedIcon: Icon(Icons.school),
            label: 'Courses',
          ),
          NavigationDestination(icon: Icon(Icons.checklist), label: 'Tasks'),
          NavigationDestination(
            icon: Icon(Icons.grade_outlined),
            selectedIcon: Icon(Icons.grade),
            label: 'Grades',
          ),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    );
  }
}
