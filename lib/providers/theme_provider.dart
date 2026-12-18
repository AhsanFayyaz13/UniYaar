// Remembers the Appearance choice in Settings (System / Light / Dark) and
// tells MaterialApp in main.dart to redraw with it. Saved in the settings
// table under SettingsKeys.themeMode, so it survives restarts.

import 'package:material_ui/material_ui.dart';

import '../repositories/settings_repo.dart';
import '../utils/constants.dart';

class ThemeProvider extends ChangeNotifier {
  final SettingsRepo settingsRepo;

  // Follow the phone's setting until the student picks one.
  ThemeMode _mode = ThemeMode.system;

  ThemeProvider({required this.settingsRepo});

  ThemeMode get mode => _mode;

  /// Reads the saved choice. If it can't be read, the app keeps System.
  Future<void> load() async {
    try {
      final String? saved = await settingsRepo.getString(
        SettingsKeys.themeMode,
      );
      _mode = themeModeFromSetting(saved);
      notifyListeners();
    } catch (error) {
      debugPrint('Could not load the appearance setting: $error');
    }
  }

  /// Switches the whole app at once, then saves the choice.
  Future<void> setMode(ThemeMode mode) async {
    _mode = mode;
    notifyListeners();
    await settingsRepo.setString(
      SettingsKeys.themeMode,
      themeModeToSetting(mode),
    );
  }
}

/// 'light' → ThemeMode.light, 'dark' → ThemeMode.dark, anything else
/// (including nothing saved yet) → ThemeMode.system.
ThemeMode themeModeFromSetting(String? value) {
  if (value == 'light') {
    return ThemeMode.light;
  }
  if (value == 'dark') {
    return ThemeMode.dark;
  }
  return ThemeMode.system;
}

/// The text saved in the settings table: 'system', 'light' or 'dark'.
String themeModeToSetting(ThemeMode mode) {
  switch (mode) {
    case ThemeMode.light:
      return 'light';
    case ThemeMode.dark:
      return 'dark';
    case ThemeMode.system:
      return 'system';
  }
}
