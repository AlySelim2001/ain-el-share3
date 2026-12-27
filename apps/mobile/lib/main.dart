import 'package:flutter/material.dart';

import 'config/dar_el_salam.dart';
import 'models/report.dart';
import 'services/offline_queue.dart';
import 'screens/home_screen.dart';
import 'screens/report_screen.dart';
import 'screens/status_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/emergency_screen.dart';
import 'screens/directory_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AinElShare3App());
}

class AinElShare3App extends StatelessWidget {
  const AinElShare3App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'عين الشارع',
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG'), Locale('ar')],
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0F766E),
        fontFamily: 'NotoNaskhArabic',
        visualDensity: VisualDensity.standard,
      ),
      initialRoute: '/',
      routes: {
        '/': (context) => const HomeScreen(),
        '/report': (context) => const ReportScreen(),
        '/status': (context) => const StatusScreen(),
        '/settings': (context) => const SettingsScreen(),
        '/emergency': (context) => const EmergencyScreen(),
        '/directory': (context) => const DirectoryScreen(),
      },
    );
  }
}
