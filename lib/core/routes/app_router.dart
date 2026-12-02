import 'package:flutter/material.dart';

import '../../features/startup/startup_screen.dart';
import '../../features/auth/welcome_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/email_signup_screen.dart';
import '../../features/auth/phone_signup_screen.dart';

import '../../features/loading/loading_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/shell/resident_app_shell.dart';
import '../../features/profile/profile_setup_screen.dart';
import '../../features/profile/profile_complete_screen.dart';

class AppRouter {
  // Auth screens share a similar illustrated layout with onboarding. A fade
  // avoids sliding two differently sized copies of that layout over each other.
  static Route<dynamic> _authRoute(RouteSettings settings, Widget page) =>
      PageRouteBuilder<void>(
        settings: settings,
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (context, animation, _, child) {
          if (MediaQuery.disableAnimationsOf(context)) return child;
          return FadeTransition(
            opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
            child: child,
          );
        },
      );

  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case '/':
        return MaterialPageRoute(builder: (_) => const StartupScreen());
      case '/onboarding':
        return MaterialPageRoute(builder: (_) => const OnboardingScreen());
      case '/loading':
        return MaterialPageRoute(builder: (_) => const LoadingScreen());
      case '/welcome':
        return MaterialPageRoute(builder: (_) => const WelcomeScreen());
      case '/login':
        return _authRoute(settings, const LoginScreen());
      case '/signup/email':
        return _authRoute(settings, const EmailSignupScreen());
      case '/signup/phone':
        return _authRoute(settings, const PhoneSignupScreen());
      case '/onboarding/requirements':
        return MaterialPageRoute(
          builder: (_) => const OnboardingScreen(initialPage: 1),
        );
      case '/home':
        return MaterialPageRoute(builder: (_) => const ResidentAppShell());
      case '/profile/setup':
        return MaterialPageRoute(builder: (_) => const ProfileSetupScreen());
      case '/profile/loading':
        return MaterialPageRoute(
          builder: (_) => const LoadingScreen(nextRoute: '/profile/complete'),
        );
      case '/profile/complete':
        return MaterialPageRoute(builder: (_) => const ProfileCompleteScreen());

      default:
        return MaterialPageRoute(
          builder: (_) =>
              const Scaffold(body: Center(child: Text('Page not found'))),
        );
    }
  }
}
