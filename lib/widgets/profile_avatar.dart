// Round profile picture (Today greeting, More, Settings, About you).
// Shows the saved photo, or the student's initials, or a person icon.

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../logic/profile.dart';

class ProfileAvatar extends StatelessWidget {
  final String photoPath;
  final String name;
  final double radius;

  const ProfileAvatar({
    super.key,
    required this.photoPath,
    required this.name,
    this.radius = 24,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;

    // The photo is used only if the file is still there (it could have been
    // removed, e.g. when the app's storage was cleared).
    ImageProvider? photo;
    if (photoPath.isNotEmpty && File(photoPath).existsSync()) {
      // Decode a small copy instead of the full camera-size image.
      final int pixels = (radius * 2 * 3).round();
      photo = ResizeImage(FileImage(File(photoPath)), width: pixels);
    }

    final String initials = initialsFor(name);
    Widget fallback;
    if (initials.isNotEmpty) {
      fallback = Text(
        initials,
        style: TextStyle(
          fontSize: radius * 0.7,
          fontWeight: FontWeight.w600,
          color: colors.onPrimaryContainer,
        ),
      );
    } else {
      fallback = Icon(
        Icons.person,
        size: radius,
        color: colors.onPrimaryContainer,
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: colors.primaryContainer,
      foregroundImage: photo,
      child: fallback,
    );
  }
}
