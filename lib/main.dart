import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/app_theme.dart';
import 'core/routes/app_router.dart';
import 'core/auth/auth_service.dart';
import 'core/auth/device_app_lock.dart';
import 'core/widgets/app_lock_gate.dart';

void main() {
  runApp(const IDireksyonApp());
}

class IDireksyonApp extends StatefulWidget {
  const IDireksyonApp({super.key});

  @override
  State<IDireksyonApp> createState() => _IDireksyonAppState();
}

class _IDireksyonAppState extends State<IDireksyonApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IDireksyon',
      debugShowCheckedModeBanner: false,

      // App themes
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,

      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.statusBarFor(Theme.of(context).brightness),
        child: DeviceAppLock.isMobile
            ? AppLockGate(
                auth: AuthService.instance,
                navigatorKey: _navigatorKey,
                child: child!,
              )
            : child!,
      ),

      // App routing
      navigatorKey: _navigatorKey,
      initialRoute: '/',
      onGenerateRoute: AppRouter.generateRoute,
    );
  }
}
