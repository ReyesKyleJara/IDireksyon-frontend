import '../../core/widgets/page_skeleton.dart';

import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';

class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key});

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() => _failed = false);
    try {
      final route = await AuthService.instance.startupRoute();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      Navigator.of(context).pushNamedAndRemoveUntil(route, (_) => false);
    } catch (_) {
      // A locked/unavailable secure store is not evidence of a signed-out user.
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
