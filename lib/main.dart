import 'package:flutter/material.dart';
import 'package:newapp/splashScreen.dart';
import 'package:newapp/theme/app_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://zolgmemsyqcezwnbowkn.supabase.co',
    anonKey: 'sb_publishable_1neNGTyzmoIyYbmvgFavOw_OsM5gXld',
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // You can keep your existing ThemeData, etc.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kwacha Briefing',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      // -------------------------------------------------------------
      // 1️⃣ Set the splash screen as the entry widget.
      // -------------------------------------------------------------
      home: const SplashScreen(),
    );
  }
}