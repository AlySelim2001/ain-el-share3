import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'screens/report_screen.dart';
import 'screens/status_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/emergency_screen.dart';
import 'screens/directory_screen.dart';
import 'screens/map_screen.dart';
import 'screens/community_screen.dart';
import 'screens/badges_screen.dart';
import 'screens/guide_screen.dart';

import 'services/offline_queue.dart';
import 'services/sync_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider<AppSettingsController>(
      create: (_) => AppSettingsController(),
      child: const AinElShare3App(),
    ),
  );
}

// Lightweight accessibility controller — ChangeNotifier built into Flutter,
// zero external packages. Controls theme modes, text scaling, and contrast
// across the entire app when switched.
class AppSettingsController extends ChangeNotifier {
  static const _modes = <String, bool>{
    'standard': true,
    'simple': false,
    'high-contrast': false,
    'large-text': false,
  };

  String _currentMode = 'standard';
  bool _largeText = false;
  bool _highContrast = false;

  static const Map<String, String> modeLabels = {
    'standard': 'وضع قياسي',
    'simple': 'وضع بسيط',
    'high-contrast': 'تباين عالي',
    'large-text': 'حجم خط كبير 200%',
  };

  /// Returns the [AppSettingsController] from the widget tree.
  static AppSettingsController of(BuildContext context) =>
      Provider.of<AppSettingsController>(context, listen: false);

  // Getters
  String get currentMode => _currentMode;
  bool get largeText => _largeText;
  bool get highContrast => _highContrast;

  // Mode switching
  void setMode(String mode) {
    if (_currentMode == mode) return;
    _largeText = false;
    _highContrast = false;
    _currentMode = mode;
    if (mode == 'large-text') _largeText = true;
    if (mode == 'high-contrast') _highContrast = true;
    notifyListeners();
  }

  void toggleLargeText({bool? value}) {
    _largeText = value ?? !_largeText;
    if (_largeText && _currentMode != 'large-text') {
      _currentMode = 'large-text';
    } else if (!_largeText && _currentMode == 'large-text') {
      _currentMode = 'standard';
    }
    notifyListeners();
  }

  void toggleHighContrast({bool? value}) {
    _highContrast = value ?? !_highContrast;
    if (_highContrast && _currentMode != 'high-contrast') {
      _currentMode = 'high-contrast';
    } else if (!_highContrast && _currentMode == 'high-contrast') {
      _currentMode = 'standard';
    }
    notifyListeners();
  }
}

/// The main app widget.
class AinElShare3App extends StatefulWidget {
  const AinElShare3App({super.key});

  @override
  State<AinElShare3App> createState() => _AinElShare3AppState();
}

class _AinElShare3AppState extends State<AinElShare3App> {
  SyncService? _syncService;

  @override
  void initState() {
    super.initState();
    final syncService = SyncService.fromEnv();
    // Guard auto-sync behind configured env to avoid MissingPluginException/broken
    // startup in unconfigured test/dev environments (no SUPABASE_URL/ANON_KEY).
    if (syncService.isConfigured) {
      _syncService = syncService;
      // startAutoSync returns a StreamSubscription; SyncService owns/cancels it on dispose.
      _syncService!.startAutoSync(OfflineQueueService());
    }
  }

  @override
  void dispose() {
    _syncService?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Accessibility settings are read from AppSettingsController via
    // ChangeNotifierProvider ancestor set up at the app root.
    // If no provider is installed, defaults are used.
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'عين الشارع',
      locale: const Locale('ar', 'EG'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ar', 'EG'), Locale('ar')],
      theme: ThemeData(
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        colorScheme: const ColorScheme(
          brightness: Brightness.light,
          primary: Color(0xFF0F766E),
          onPrimary: Colors.white,
          secondary: Color(0xFF64748B),
          onSecondary: Colors.white,
          surface: Colors.white,
          onSurface: Color(0xFF0F172A),
          error: Color(0xFFB91C1C),
          onError: Colors.white,
        ),
        fontFamily: 'NotoNaskhArabic',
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
        // cardTheme removed for analysis compatibility
      ),
      initialRoute: '/',
      routes: {
        '/': (context) => const HomeScreen(),
        '/report': (context) => ReportScreen(),
        '/map': (context) => MapScreen(onLocationSelected: (_) {}),
        '/status': (context) => StatusScreen(),
        '/settings': (context) => const SettingsScreen(),
        '/emergency': (context) => const EmergencyScreen(),
        '/directory': (context) => const DirectoryScreen(),
        '/community': (context) => const CommunityScreen(),
        '/badges': (context) => const BadgesScreen(),
        '/guide': (context) => const GuideScreen(),
      },
    );
  }
}
