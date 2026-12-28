import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Flutter-dependent helpers. Keep them out of `utils.dart`, which has to stay usable from pure Dart (see bin/gceditor_mcp.dart).
abstract class UiUtils {
  static bool isIOs(BuildContext context) => Theme.of(context).platform == TargetPlatform.iOS;

  static void exit() {
    SystemNavigator.pop(animated: true);
  }

  static Color randomColor() {
    return Color(0xFF000000 + (Random().nextInt(0x00FFFFFF)));
  }

  static Widget rowDivider([double height = 10]) {
    return SizedBox(
      height: height,
    );
  }

  static MaterialColor createMaterialColor(Color color) {
    final strengths = <double>[.05];
    final swatch = <int, Color>{};
    final r = (color.r * 255.0).round();
    final g = (color.g * 255.0).round();
    final b = (color.b * 255.0).round();

    for (var i = 1; i < 10; i++) {
      strengths.add(0.1 * i);
    }
    for (final strength in strengths) {
      final ds = 0.5 - strength;
      swatch[(strength * 1000).round()] = Color.fromRGBO(
        r + ((ds < 0 ? r : (255 - r)) * ds).round(),
        g + ((ds < 0 ? g : (255 - g)) * ds).round(),
        b + ((ds < 0 ? b : (255 - b)) * ds).round(),
        1,
      );
    }
    return MaterialColor(color.toARGB32(), swatch);
  }

  static void rebuildAllChildren(BuildContext context) {
    void rebuild(Element el) {
      el.markNeedsBuild();
      el.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }
}
