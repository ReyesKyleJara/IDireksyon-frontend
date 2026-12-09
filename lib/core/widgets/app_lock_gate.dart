import 'package:flutter/material.dart';

import '../../features/auth/app_lock_screen.dart';
import '../../features/auth/login_screen.dart';
import '../auth/auth_service.dart';
import '../auth/device_app_lock.dart';

class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.auth,
    required this.navigatorKey,
    required this.child,
    this.authenticate = DeviceAppLock.authenticate,
    this.now = DateTime.now,
  });

  final AuthService auth;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  final Future<bool> Function() authenticate;
  final DateTime Function() now;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  static const _timeout = Duration(minutes: 5);

  DateTime? _backgroundedAt;
  bool _locked = false;
  bool _cover = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final enabled = widget.auth.appLockEnabled && widget.auth.token != null;
    if (state == AppLifecycleState.resumed) {
      final backgroundedAt = _backgroundedAt;
      _backgroundedAt = null;
      final timedOut =
          backgroundedAt != null &&
          widget.now().difference(backgroundedAt) >= _timeout;
      if (_cover || (enabled && timedOut && !_locked)) {
        setState(() {
          _cover = false;
          _locked = _locked || (enabled && timedOut);
        });
      }
    } else if (enabled) {
      if (state == AppLifecycleState.hidden ||
          state == AppLifecycleState.paused) {
        _backgroundedAt ??= widget.now();
      }
      if (!_cover) setState(() => _cover = true);
    }
  }

  Future<void> _unlock() async {
    final valid = await widget.auth.validateSessionForUnlock();
    if (!mounted) return;
    if (valid) {
      setState(() => _locked = false);
    } else {
      _showLogin();
    }
  }

  Future<void> _usePassword() async {
    await widget.auth.signInWithPassword();
    if (mounted) _showLogin();
  }

  void _showLogin() {
    widget.navigatorKey.currentState!.pushAndRemoveUntil(
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: '/login'),
        transitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => const LoginScreen(),
      ),
      (_) => false,
    );
    setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    final hideApp = _locked || _cover;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: hideApp,
          child: ExcludeFocus(
            excluding: hideApp,
            child: TickerMode(enabled: !hideApp, child: widget.child),
          ),
        ),
        if (_locked)
          HeroControllerScope.none(
            child: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => AppLockScreen(
                  onUnlocked: _unlock,
                  onPassword: _usePassword,
                  authenticate: widget.authenticate,
                ),
              ),
            ),
          ),
        if (_cover)
          ColoredBox(color: Theme.of(context).scaffoldBackgroundColor),
      ],
    );
  }
}
