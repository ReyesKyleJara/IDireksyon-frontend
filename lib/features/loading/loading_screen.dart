import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';

import 'package:lottie/lottie.dart';

class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key, this.nextRoute = '/home', this.onComplete});

  final String nextRoute;
  final void Function(BuildContext context)? onComplete;

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen> {
  Timer? _navigationTimer;

  @override
  void initState() {
    super.initState();
    _navigationTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        if (widget.onComplete != null) {
          widget.onComplete!(context);
        } else {
          Navigator.of(context).pushReplacementNamed(widget.nextRoute);
        }
      }
    });
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.statusBarFor(Theme.of(context).brightness),
      child: Scaffold(
        // Match the background embedded in each Lottie animation.
        backgroundColor: dark ? const Color(0xFF111B28) : Colors.white,
        body: Center(
          child: Lottie.asset(
            dark ? 'assets/loading_dark.json' : 'assets/loading.json.json',
            animate: !MediaQuery.disableAnimationsOf(context),
            repeat: true,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
