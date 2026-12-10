import '../../core/widgets/page_skeleton.dart';

import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../auth/app_lock_screen.dart';
import '../shell/resident_app_shell.dart';

class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key});

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  bool _failed = false;
  bool _locked = false;
  bool _validatingSavedSession = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start({bool deviceUnlocked = false}) async {
    setState(() {
      _failed = false;
      _validatingSavedSession = false;
    });
    try {
      final route = await AuthService.instance.startupRoute(
        deviceUnlocked: deviceUnlocked,
        onValidatingSavedSession: () {
          if (mounted && !_locked) {
            setState(() => _validatingSavedSession = true);
          }
        },
      );
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (route == AuthService.lockedStartupRoute) {
        setState(() => _locked = true);
        return;
      }
      Navigator.of(context).pushNamedAndRemoveUntil(route, (_) => false);
    } catch (_) {
      // A locked/unavailable secure store is not evidence of a signed-out user.
      if (_locked) rethrow;
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _usePassword() async {
    await AuthService.instance.signInWithPassword();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
  }

  @override
  Widget build(BuildContext context) => _locked
      ? AppLockScreen(
          onUnlocked: () => _start(deviceUnlocked: true),
          onPassword: _usePassword,
        )
      : Scaffold(
          bottomNavigationBar: _validatingSavedSession && !_failed
              ? const ResidentBottomBar(currentIndex: 0)
              : null,
          body: _failed
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Could not restore your saved session.'),
                      TextButton(onPressed: _start, child: const Text('Retry')),
                    ],
                  ),
                )
              : const SafeArea(
                  child: PageSkeleton(
                    label: 'Loading app',
                    padding: EdgeInsets.fromLTRB(20, 28, 20, 24),
                  ),
                ),
        );
}
