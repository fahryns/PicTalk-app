import 'package:material_ui/material_ui.dart';

/// PicTalk palette — near-black surfaces, lime accent, and the purple / cyan /
/// green gradient family used by photo cards.
class AppColors {
  const AppColors._();

  static const Color background = Color(0xFF070907);
  static const Color backgroundElevated = Color(0xFF0C0F0C);
  static const Color surface = Color(0xFF121612);
  static const Color surfaceHigh = Color(0xFF181D18);
  static const Color surfaceHighest = Color(0xFF20261F);

  static const Color lime = Color(0xFFC8FF3D);
  static const Color limeSoft = Color(0xFFE4FF9C);
  static const Color limeDeep = Color(0xFF9CD318);

  static const Color textPrimary = Color(0xFFF5F8F1);
  static const Color textSecondary = Color(0xFFB7BFB2);
  static const Color textMuted = Color(0xFF7F887B);
  static const Color textFaint = Color(0xFF5A6357);

  static const Color border = Color(0xFF252B23);
  static const Color borderSoft = Color(0xFF1B201A);

  static const Color purple = Color(0xFF9E7BFF);
  static const Color violet = Color(0xFF6C4DFF);
  static const Color cyan = Color(0xFF4AE3D6);
  static const Color green = Color(0xFF67E887);
  static const Color pink = Color(0xFFFF7AB6);
  static const Color orange = Color(0xFFFFA45C);
  static const Color red = Color(0xFFFF6B6B);
  static const Color blue = Color(0xFF5AA9FF);

  static const Color online = Color(0xFF67E887);
  static const Color offline = Color(0xFF5A6357);

  static const List<Color> photoGradients = [
    purple,
    cyan,
    green,
    pink,
    orange,
    violet,
  ];

  static List<Color> gradientFor(String seed) {
    final index = seed.codeUnits.fold<int>(0, (value, unit) => value + unit);
    final start = photoGradients[index % photoGradients.length];
    final end = photoGradients[(index + 2) % photoGradients.length];
    return [
      Color.lerp(start, Colors.black, 0.25)!,
      Color.lerp(end, Colors.black, 0.55)!,
    ];
  }

  static const LinearGradient cardGlow = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1B2A12), Color(0xFF101610), Color(0xFF0B0E0B)],
  );

  static const LinearGradient limeGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE2FF8D), Color(0xFFC8FF3D), Color(0xFF9EDB1D)],
  );

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF27331B), Color(0xFF141A13), Color(0xFF0F120E)],
  );
}
