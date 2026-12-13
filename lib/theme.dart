import 'package:flutter/material.dart';

const kAccent = Color(0xFF00D4FF);
const kBg = Color(0xFF0A0E17);
const kCard = Color(0xFF141B2A);

ThemeData hu92Theme() => ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: kBg,
      colorScheme: const ColorScheme.dark(primary: kAccent, surface: kCard),
      appBarTheme: const AppBarTheme(backgroundColor: kBg, elevation: 0),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: kCard,
        indicatorColor: Color(0x3300D4FF),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: kAccent,
        thumbColor: kAccent,
        inactiveTrackColor: Colors.white24,
      ),
    );
