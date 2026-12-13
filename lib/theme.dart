import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kBg = Color(0xFF0A0E17);
const kCard = Color(0xFF141B2A);

/// لوحة ألوان للتطبيق (لونان متدرجان + إيموجي + اسم)
class Palette {
  final String name;
  final String emoji;
  final Color c1;
  final Color c2;
  const Palette(this.name, this.emoji, this.c1, this.c2);
}

const List<Palette> kPalettes = [
  Palette('سماوي', '🌊', Color(0xFF00D4FF), Color(0xFF3B6FD4)),
  Palette('بنفسجي', '🔮', Color(0xFFB388FF), Color(0xFF6A3DE8)),
  Palette('وردي', '🌸', Color(0xFFFF6FAE), Color(0xFFD42E7C)),
  Palette('ناري', '🔥', Color(0xFFFF9248), Color(0xFFE5392B)),
  Palette('أخضر', '🌿', Color(0xFF3DDC97), Color(0xFF0F9B6B)),
  Palette('ذهبي', '👑', Color(0xFFFFD25E), Color(0xFFE08A00)),
];

/// يحفظ اللون المختار ويبلغ التطبيق لتغيير الثيم فوراً
class ThemeController {
  ThemeController._();
  static final ThemeController instance = ThemeController._();

  final ValueNotifier<int> palette = ValueNotifier<int>(0);

  void load(SharedPreferences p) {
    var v = p.getInt('palette') ?? 0;
    if (v < 0 || v >= kPalettes.length) v = 0;
    palette.value = v;
  }

  Future<void> set(int i, SharedPreferences p) async {
    palette.value = i;
    await p.setInt('palette', i);
  }
}

ThemeData hu92Theme(Palette p) => ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: kBg,
      colorScheme: ColorScheme.dark(
        primary: p.c1,
        secondary: p.c2,
        surface: kCard,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: kBg,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: kCard,
        indicatorColor: p.c1.withAlpha(60),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: p.c1,
        thumbColor: p.c1,
        inactiveTrackColor: Colors.white24,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
    );

/// هاش ثابت بين مرات التشغيل (لا نعتمد على hashCode)
int hashOf(String s) {
  var h = 7;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return h;
}

/// لونان متدرجان مختلفان لكل أغنية/فيديو/مجلد حسب اسمه
List<Color> gradFor(String seed) {
  final hue = (hashOf(seed) % 360).toDouble();
  return [
    HSLColor.fromAHSL(1, hue, 0.72, 0.56).toColor(),
    HSLColor.fromAHSL(1, (hue + 45) % 360, 0.78, 0.36).toColor(),
  ];
}
