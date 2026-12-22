import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main_page.dart';
import 'login/login_page.dart';
import 'providers/auth_provider.dart';
import 'services/biometric_auth_service.dart';
import 'login/onboarding_ques.dart';
import 'splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://szjnitnglsxsneqvrrci.supabase.co',
    anonKey:'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN6am5pdG5nbHN4c25lcXZycmNpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUwMDQxNDAsImV4cCI6MjExMDU4MDE0MH0.P3WdaQ3gUGijHG2NjgnUqYkOXLGJnEEdOX-NYLjR5-8');

  runApp(const ProviderScope(child: MyApp()));

}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SetMeFit',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: SplashScreen(
        nextScreenBuilder: () => const PostSplashGate(),
      ),
    );
  }
}

class PostSplashGate extends ConsumerStatefulWidget {
  final WidgetBuilder? unauthenticatedBuilder;
  final WidgetBuilder? dashboardBuilder;
  final WidgetBuilder? biometricLockBuilder;

  const PostSplashGate({
    super.key,
    this.unauthenticatedBuilder,
    this.dashboardBuilder,
    this.biometricLockBuilder,
  });

  @override
  ConsumerState<PostSplashGate> createState() => _PostSplashGateState();
}

class _PostSplashGateState extends ConsumerState<PostSplashGate> {
  late final Future<StartupDestination> _startupFuture;

  @override
  void initState() {
    super.initState();
    _startupFuture =
        ref.read(biometricAuthServiceProvider).resolveStartupState();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<StartupDestination>(
      future: _startupFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: Color(0xFF0F0F23),
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFF00E5FF)),
            ),
          );
        }
        switch (snapshot.data ?? StartupDestination.unauthenticated) {
          case StartupDestination.dashboard:
            return widget.dashboardBuilder?.call(context) ?? const MainPage();
          case StartupDestination.biometricLock:
            return widget.biometricLockBuilder?.call(context) ??
                const MainPage(lockOnOpen: true);
          case StartupDestination.unauthenticated:
            return widget.unauthenticatedBuilder?.call(context) ??
                const ChoiceScreen();
        }
      },
    );
  }
}



class ChoiceScreen extends ConsumerWidget {
  const ChoiceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0F0F23),
              Color(0xFF1A1A3D),
              Color(0xFF2A2A5E),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.all(40),
                child: Column(
                  children: [
                    Text(
                      'START YOUR',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 1.5,
                      ),
                    ),
                    Text(
                      'FITNESS JOURNEY',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF00E5FF),
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              Spacer(),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 40),
                child: Column(
                  children: [
                    // New User Button - Navigate to Questionnaire
                    GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          PageRouteBuilder(
                            pageBuilder: (context, animation, secondaryAnimation) =>
                                OnboardingFlow(),
                            transitionsBuilder:
                                (context, animation, secondaryAnimation, child) {
                              return Transform.scale(
                                scale: Tween<double>(begin: 0.9, end: 1.0)
                                    .animate(animation)
                                    .value, // ✅ FIXED
                                child: child,
                              );
                            },
                          ),
                        );
                      },
                      child: Container(
                        height: 80,
                        width: double.infinity,
                        margin: EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Color(0xFF00D4FF),
                              Color(0xFF0099CC),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(25),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0xFF00D4FF).withOpacity(0.4),
                              blurRadius: 20,
                              offset: Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.person_add, color: Colors.white, size: 28),
                            SizedBox(width: 15),
                            Text(
                              'NEW USER',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Existing User Button - Navigate to LoginPage
                    GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          PageRouteBuilder(
                            pageBuilder: (context, animation, secondaryAnimation) =>
                                LoginPage(preLoginData: {}),
                            transitionsBuilder:
                                (context, animation, secondaryAnimation, child) {
                              return Transform.scale(
                                scale: Tween<double>(begin: 0.9, end: 1.0)
                                    .animate(animation)
                                    .value, // ✅ FIXED
                                child: child,
                              );
                            },
                          ),
                        );
                      },
                      child: Container(
                        height: 80,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Color(0xFF6366F1),
                              Color(0xFF8B5CF6),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(25),
                          border: Border.all(
                            color: Color(0xFF00E5FF).withOpacity(0.3),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0xFF6366F1).withOpacity(0.3),
                              blurRadius: 20,
                              offset: Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.lock_open, color: Colors.white, size: 28),
                            SizedBox(width: 15),
                            Text(
                              'EXISTING USER',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 60),
            ],
          ),
        ),
      ),
    );
  }
}
