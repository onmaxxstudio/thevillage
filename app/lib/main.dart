import 'widgets/gathering_reminder.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_fonts/google_fonts.dart';

import 'firebase_options.dart';
import 'navigation/deferred_village_app_shell.dart';
import 'screens/shared_plan_guest_screen.dart';
import 'screens/village_promise_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/auth_service.dart';
import 'services/site_analytics.dart';
import 'widgets/browser_layout_width.dart';
import 'widgets/village_responsive_layout.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on UnsupportedError {
    // The UI remains available for preview before `flutterfire configure`.
    // AuthService shows a clear setup error instead of bypassing sign-in.
  }
  startSiteAnalytics();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    if (Firebase.apps.isEmpty) return _buildApp(false);
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      initialData: FirebaseAuth.instance.currentUser,
      builder: (context, snapshot) => _buildApp(snapshot.data != null),
    );
  }

  Widget _buildApp(bool signedIn) {
    const villageSage = Color(0xFF6D7C5A);
    const warmCream = Color(0xFFF7EFE1);
    const deepSlate = Color(0xFF2F3A2E);

    final sharedPlan = Uri.base.queryParameters['sharedPlan'];
    final baseTextTheme = ThemeData.light().textTheme.apply(
      bodyColor: deepSlate,
      displayColor: deepSlate,
    );
    // The public welcome screen is static and does not need the full
    // runtime font downloads. Keep full Inter on member/shared-plan routes.
    final textTheme = signedIn || (sharedPlan?.isNotEmpty ?? false)
        ? GoogleFonts.interTextTheme(baseTextTheme)
        : baseTextTheme.apply(fontFamily: 'VillageLandingSans');

    return MaterialApp(
      title: 'Ask the Village',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: villageSage,
          brightness: Brightness.light,
          primary: villageSage,
          onPrimary: Colors.white,
          surface: warmCream,
        ),
        scaffoldBackgroundColor: warmCream,
        textTheme: textTheme,
        appBarTheme: const AppBarTheme(
          backgroundColor: warmCream,
          elevation: 0,
          foregroundColor: deepSlate,
        ),
      ),
      builder: kIsWeb
          ? (context, child) => VillageResponsiveLayout(
                isPhone: phoneBrowserWidth() != null,
                child: child ?? const SizedBox.shrink(),
              )
          : null,
      home: Uri.base.queryParameters['sharedPlan']?.isNotEmpty == true
          ? SharedPlanGuestScreen(token: Uri.base.queryParameters['sharedPlan']!)
          : Firebase.apps.isEmpty
              ? const WelcomeScreen()
              : const _AuthGate(),
    );
  }
}


class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    final auth = AuthService();
    return StreamBuilder<User?>(
      stream: auth.authStateChanges(),
      initialData: auth.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (user == null) return const WelcomeScreen();
        return _SignedInDestination(key: ValueKey(user.uid), auth: auth);
      },
    );
  }
}

class _SignedInDestination extends StatefulWidget {
  const _SignedInDestination({super.key, required this.auth});

  final AuthService auth;

  @override
  State<_SignedInDestination> createState() => _SignedInDestinationState();
}

class _SignedInDestinationState extends State<_SignedInDestination> {
  late Future<bool> acceptedPromise = widget.auth.hasAcceptedVillagePromise();

  void _retry() {
    final pending = widget.auth.hasAcceptedVillagePromise();
    setState(() {
      acceptedPromise = pending;
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: acceptedPromise,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('We could not open your Village account.'),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _retry, child: const Text('Try again')),
                ],
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return snapshot.data!
            ? const GatheringReminder(child: DeferredVillageAppShell())
            : const VillagePromiseScreen();
      },
    );
  }
}
