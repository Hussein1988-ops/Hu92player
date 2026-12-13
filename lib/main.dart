import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:media_kit/media_kit.dart';

import 'engine.dart';
import 'home_page.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await Hu92Engine.instance.init();
  runApp(const Hu92App());
}

class Hu92App extends StatelessWidget {
  const Hu92App({super.key});

  @override
  Widget build(BuildContext context) {
    // تغيير اللون من نافذة الألوان يعيد بناء الثيم فوراً
    return ValueListenableBuilder<int>(
      valueListenable: ThemeController.instance.palette,
      builder: (_, i, __) => MaterialApp(
        title: 'Hu92player',
        debugShowCheckedModeBanner: false,
        theme: hu92Theme(kPalettes[i]),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const HomePage(),
      ),
    );
  }
}
