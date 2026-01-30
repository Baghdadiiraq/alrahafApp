import 'package:alrahaf/home.dart';
import 'package:alrahaf/messaging_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  _initializeOneSignal();

  await Supabase.initialize(
    url: "https://bsdxcjunxdqkkfyyuxeh.supabase.co",
    anonKey:
        "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImJzZHhjanVueGRxa2tmeXl1eGVoIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjA3NDA5MTksImV4cCI6MjA3NjMxNjkxOX0.bu8zLl9SFPjoJD9J5m7SQdA-mv4qX6_jlAwCZpxBkbw",
  );

  runApp(const MyApp());
}

/// ==================
/// OneSignal
/// ==================
void _initializeOneSignal() {
  OneSignal.Debug.setLogLevel(OSLogLevel.verbose);
  OneSignal.initialize("cff12ebc-ebbc-4d2f-ba95-5db6ffbf2645");
  OneSignal.Notifications.requestPermission(true);

  OneSignal.Notifications.addForegroundWillDisplayListener((event) {
    event.notification.display();
  });

  OneSignal.Notifications.addClickListener((event) {
    final data = event.notification.additionalData;
    handleNotificationNavigation(data);
  });
}

void handleNotificationNavigation(Map<String, dynamic>? data) {
  if (data == null) return;

  final type = data['type'];
  final chatId = data['chatId'];

  if (chatId == null) return;

  navigatorKey.currentState?.push(
    MaterialPageRoute(
      builder: (_) {
        if (type == "consultation") {
          return MessagingScreen(
            conversationId: int.tryParse(chatId.toString()),
          );
        } else if (type == "booking") {
          return MessagingScreen(bookingId: int.tryParse(chatId.toString()));
        } else if (type == "support") {
          return MessagingScreen(supportId: int.tryParse(chatId.toString()));
        }
        return const Home();
      },
    ),
  );
}

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// ==================
/// App
/// ==================
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Alrahaf Dashboard',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0a3b55)),
        useMaterial3: true,
        fontFamily: 'DIN',
      ),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const SplashScreen(),
    );
  }
}

/// ==================
/// Splash
/// ==================
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late VideoPlayerController _controller;
  String? _videoError;

  @override
  void initState() {
    super.initState();
    _initVideo();
    _navigateNext();
  }

  Future<void> _initVideo() async {
    try {
      _controller = VideoPlayerController.asset('assets/alrahaf_logo.mp4');
      await _controller.initialize();
      if (!mounted) return;

      _controller
        ..setLooping(false)
        ..setVolume(0)
        ..play();

      setState(() {});
    } catch (e) {
      _videoError = e.toString();
      setState(() {});
    }
  }

  // Future<bool> _isAppInDebugMode() async {
  //   try {
  //     final supabase = Supabase.instance.client;

  //     final res = await supabase
  //         .from('debaging')
  //         .select('relese')
  //         .order('created_at', ascending: false)
  //         .limit(1)
  //         .maybeSingle();

  //     if (res == null) return false;

  //     const int blockedRelease = 1;
  //     return res['relese'] == blockedRelease;
  //   } catch (e) {
  //     debugPrint('Debug check error: $e');
  //     return false;
  //   }
  // }

  Future<void> _navigateNext() async {
    final prefs = await SharedPreferences.getInstance();
    final userToken = prefs.getString('user_token');

    await Future.delayed(const Duration(seconds: 5));
    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => userToken != null && userToken.isNotEmpty
            ? const Home()
            : const Home(),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 800),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.6, 1.0],
            colors: [
              Color.fromARGB(255, 38, 156, 176),
              Color.fromARGB(255, 21, 81, 114),
              Color(0xFF0a3b55),
            ],
          ),
        ),
        child: Center(
          child: _videoError != null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error, color: Colors.white, size: 48),
                    const SizedBox(height: 8),
                    const Text(
                      'Video error',
                      style: TextStyle(color: Colors.white),
                    ),
                    Text(
                      _videoError!,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                )
              : _controller.value.isInitialized
              ? SizedBox(
                  width: 200,
                  child: AspectRatio(
                    aspectRatio: _controller.value.aspectRatio,
                    child: ColorFiltered(
                      colorFilter: const ColorFilter.matrix(<double>[
                        1,
                        0,
                        0,
                        0,
                        0,
                        0,
                        1,
                        0,
                        0,
                        0,
                        0,
                        0,
                        1,
                        0,
                        0,
                        0.2126,
                        0.7152,
                        0.0722,
                        0,
                        0,
                      ]),
                      child: VideoPlayer(_controller),
                    ),
                  ),
                )
              : const CircularProgressIndicator(color: Colors.transparent),
        ),
      ),
    );
  }
}
