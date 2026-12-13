import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:media_kit/media_kit.dart';

import 'engine.dart';
import 'home_page.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Hu92Boot());
}

/// يعرض شاشة تحميل فوراً، ثم يجهّز المشغل. إذا فشل يعرض سبب الخطأ بدل الشاشة البيضاء.
class Hu92Boot extends StatefulWidget {
  const Hu92Boot({super.key});

  @override
  State<Hu92Boot> createState() => _Hu92BootState();
}

class _Hu92BootState extends State<Hu92Boot> {
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      MediaKit.ensureInitialized();
      await Hu92Engine.instance.init().timeout(const Duration(seconds: 25));
      if (mounted) setState(() => _ready = true);
    } catch (e, st) {
      if (mounted) setState(() => _error = '$e\n\n$st');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const Hu92App();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: hu92Theme(kPalettes[0]),
      home: Scaffold(
        body: Center(
          child: _error == null
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('🎧', style: TextStyle(fontSize: 56)),
                    SizedBox(height: 16),
                    CircularProgressIndicator(),
                  ],
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('⚠️ تعذّر تشغيل التطبيق',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      SelectableText(
                        _error!,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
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
