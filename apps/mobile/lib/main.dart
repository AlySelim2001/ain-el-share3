import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/report_screen.dart';
import 'screens/status_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/emergency_screen.dart';
import 'screens/directory_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (FlutterErrorDetails error) {
    // Non-crashing: log only, never freeze the UI
    print('Flutter error handled silently: ${error.exception}');
  };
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
        // --- Explicit high-contrast colors (WCAG 2.2 AA/AAA) ---
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        colorScheme: const ColorScheme(
          brightness: Brightness.light,
          primary: Color(0xFF0F766E), // Teal dark clear
          onPrimary: Colors.white, // White text on primary
          secondary: Color(0xFF64748B), // Slate secondary
          onSecondary: Colors.white,
          surface: Colors.white, // White cards/ surfaces
          onSurface: Color(0xFF0F172A), // Black khaali on surface
          error: Color(0xFFB91C1C), // Red error
          onError: Colors.white,
        ),
        fontFamily: 'NotoNaskhArabic',
        // Minimum tap target 56px, comfortable font size for seniors
        textTheme: const TextTheme(
          displaySmall: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Color(0xFF0F172A),
          ),
          labelLarge: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Color(0xFF0F172A),
          ),
          bodyMedium: TextStyle(fontSize: 15, color: Color(0xFF475569)),
        ),
        visualDensity: VisualDensity.standard,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0F766E),
          foregroundColor: Colors.white,
          elevation: 0,
          titleTextStyle: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        cardTheme: const CardTheme(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.all(4),
          shape: const RoundedRectangleBorder(
            borderSide: BorderSide(color: Color(0xFFCBD5E1), width: 2),
            borderRadius: BorderRadius.only(
              topLeft: Radius(16),
              topRight: Radius(16),
              bottomLeft: Radius(16),
              bottomRight: Radius(16),
            ),
          ),
        ),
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
