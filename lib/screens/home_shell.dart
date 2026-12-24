// The main screen with the bottom NavigationBar and its 5 tabs:
// Today · Courses · Tasks · Grades · More (SPEC §4 navigation).

import 'package:material_ui/material_ui.dart';

import 'courses/courses_screen.dart';
import 'grades/grades_screen.dart';
import 'more/more_screen.dart';
import 'tasks/tasks_screen.dart';
import 'today/today_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  int _tasksRefreshKey = 0;
  int _coursesRefreshKey = 0;
  int _gradesRefreshKey = 0;

  void _selectTab(int index) {
    setState(() {
      if (index == 3 && _selectedIndex != 3) {
        _gradesRefreshKey++;
      }
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack keeps each tab's state when switching tabs.
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          TodayScreen(
            active: _selectedIndex == 0,
            onViewTasks: () => _selectTab(2),
            onTasksChanged: () => setState(() => _tasksRefreshKey++),
            onCoursesChanged: () => setState(() => _coursesRefreshKey++),
          ),
          CoursesScreen(key: ValueKey('courses-$_coursesRefreshKey')),
          TasksScreen(key: ValueKey('tasks-$_tasksRefreshKey')),
          GradesScreen(key: ValueKey<int>(_gradesRefreshKey)),
          const MoreScreen(),
        ],
      ),
      // The bar has a fixed height, so its labels grow at most 1.3×
      // with large phone font sizes; the rest of the app grows fully.
      bottomNavigationBar: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _selectTab,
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
      ),
    );
  }
}
