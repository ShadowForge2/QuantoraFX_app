import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'providers/device_provider.dart';
import 'providers/bot_provider.dart';
import 'screens/home_screen.dart';
import 'screens/welcome/welcome_screen.dart';
import 'services/notification_service.dart';
import 'theme.dart';

const _supabaseUrl = 'https://tphxjgpnevienqkjbkdm.supabase.co';
const _supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InRwaHhqZ3BuZXZpZW5xa2pia2RtIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODE2NTcyMzksImV4cCI6MjA5NzIzMzIzOX0.37PjdzNHPijowLRsFSRBOTjZpKkWrg2JV7ZJ3-i_Np4';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
}

Future<void> _initSupabase() async {
  try {
    await Supabase.initialize(url: _supabaseUrl, anonKey: _supabaseAnonKey)
        .timeout(const Duration(seconds: 8));
  } catch (e) {
    debugPrint('Supabase init failed: $e');
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  ErrorWidget.builder = (details) {
    debugPrint('UI ERROR: ${details.exception}\n${details.stack}');
    final msg = kReleaseMode
        ? 'Something went wrong. Please refresh.\n\n${details.exception}'
        : details.exception.toString();
    return Container(
      color: kDarkBg,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SingleChildScrollView(
          child: Text(
            msg,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              decoration: TextDecoration.none,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('UNCAUGHT PLATFORM: $error\n$stack');
    return true;
  };

  if (!kIsWeb) {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    } catch (e) {
      debugPrint('Firebase init failed: $e');
    }
  }

  if (kIsWeb) {
    unawaited(_initSupabase());
  } else {
    await _initSupabase();
  }

  if (!kIsWeb) {
    try {
      NotificationService.instance.init();
    } catch (e) {
      debugPrint('Notification init failed: $e');
    }
    try {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    } catch (e) {
      debugPrint('Orientation lock failed: $e');
    }
    try {
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
        ),
      );
    } catch (e) {
      debugPrint('System UI style failed: $e');
    }
  }

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FATAL: ${details.exception}\n${details.stack}');
  };

  runZonedGuarded(
    () => runApp(const QuantorafxApp()),
    (error, stack) => debugPrint('UNCAUGHT: $error\n$stack'),
  );
}

class QuantorafxApp extends StatelessWidget {
  const QuantorafxApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => DeviceProvider()),
        ChangeNotifierProxyProvider<DeviceProvider, BotProvider>(
          create: (ctx) => BotProvider(ctx.read<DeviceProvider>()),
          update: (ctx, device, prev) => prev!,
        ),
      ],
      child: MaterialApp(
        title: 'Quantorafx',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: kDarkBg,
          colorScheme: const ColorScheme.dark(
            primary: kGold,
            secondary: kGold,
            surface: kDarkSurface,
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: kDarkSurface,
            foregroundColor: Colors.white,
            elevation: 0,
            centerTitle: true,
          ),
          cardTheme: CardThemeData(
            color: kDarkCard,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            elevation: 0,
          ),
          textTheme: const TextTheme(
            labelSmall: TextStyle(
                color: Color(0xFF888899), fontSize: 11, letterSpacing: 0.5),
            bodySmall: TextStyle(color: Color(0xFF888899), fontSize: 13),
            bodyMedium: TextStyle(color: Color(0xFFCCCCDD), fontSize: 14),
            bodyLarge: TextStyle(color: Colors.white, fontSize: 16),
            titleMedium: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold),
            titleLarge: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold),
          ),
          useMaterial3: true,
        ),
        builder: (context, child) {
          final content = child ?? const SizedBox.shrink();
          return LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth <= 700) return content;
              return ColoredBox(
                color: kDarkBg,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: ClipRect(child: content),
                  ),
                ),
              );
            },
          );
        },
        home: const AppEntry(),
      ),
    );
  }
}

class AppEntry extends StatelessWidget {
  const AppEntry({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<DeviceProvider>(
      builder: (context, device, _) {
        if (device.loading) {
          return const Scaffold(
            backgroundColor: kDarkBg,
            body: Center(
              child: CircularProgressIndicator(color: kGold),
            ),
          );
        }
        if (device.shouldShowWelcome) {
          return const WelcomeScreen();
        }
        return const HomeScreen();
      },
    );
  }
}
