// The UniYaar logo images (assets/logo/). Picks the light or dark version to
// match the theme. Used by the setup wizard, the More tab and empty screens.

import 'package:material_ui/material_ui.dart';

class AppLogo extends StatelessWidget {
  /// The image name without "_on_dark" and ".png", e.g. "mascot".
  final String name;
  final double height;

  /// False on empty screens, where the text already explains the screen.
  final bool readByScreenReader;

  /// The "Yaar" mascot: a letter U with a face and a graduation cap.
  const AppLogo.mascot({
    super.key,
    required this.height,
    this.readByScreenReader = true,
  }) : name = 'mascot';

  /// The mascot with the word "UniYaar" next to it.
  const AppLogo.wordmark({
    super.key,
    required this.height,
    this.readByScreenReader = true,
  }) : name = 'logo';

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    // The files are mascot.png / mascot_on_dark.png and
    // logo_on_light.png / logo_on_dark.png.
    String file;
    if (name == 'mascot') {
      file = isDark ? 'mascot_on_dark.png' : 'mascot.png';
    } else {
      file = isDark ? 'logo_on_dark.png' : 'logo_on_light.png';
    }
    return Image.asset(
      'assets/logo/$file',
      height: height,
      semanticLabel: 'UniYaar',
      excludeFromSemantics: !readByScreenReader,
    );
  }
}
