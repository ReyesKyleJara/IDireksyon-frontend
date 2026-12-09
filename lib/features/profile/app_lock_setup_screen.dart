import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppLockSetupScreen extends StatefulWidget {
  const AppLockSetupScreen({super.key});

  @override
  State<AppLockSetupScreen> createState() => _AppLockSetupScreenState();
}

class _AppLockSetupScreenState extends State<AppLockSetupScreen> {
  final _entry = TextEditingController();
  final _focus = FocusNode();
  String? _firstPin;
  String? _error;

  @override
  void dispose() {
    _entry.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() => _error = null);
    if (value.length != 6) return;

    if (_firstPin == null) {
      setState(() {
        _firstPin = value;
        _entry.clear();
      });
    } else if (value != _firstPin) {
      setState(() {
        _entry.clear();
        _error = 'PINs do not match. Try again.';
      });
    } else {
      Navigator.of(context).pop(value);
    }
  }

  void _back() {
    if (_firstPin != null) {
      setState(() {
        _firstPin = null;
        _entry.clear();
        _error = null;
      });
      _focus.requestFocus();
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final confirming = _firstPin != null;
    return PopScope(
      canPop: !confirming,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && confirming) _back();
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: theme.scaffoldBackgroundColor,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: BackButton(onPressed: _back),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      confirming ? 'Confirm your PIN' : 'Set App Lock PIN',
                      style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      confirming
                          ? 'Enter your 6-digit PIN again.'
                          : 'Choose a 6-digit PIN to unlock IDireksyon.',
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 36),
                    TextField(
                      controller: _entry,
                      focusNode: _focus,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      maxLength: 6,
                      autofillHints: null,
                      enableSuggestions: false,
                      autocorrect: false,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: _onChanged,
                      decoration: InputDecoration(
                        labelText: confirming ? 'Confirm PIN' : '6-digit PIN',
                        filled: true,
                        fillColor: colors.surface,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 17,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: colors.outlineVariant),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: colors.primary,
                            width: 1.5,
                          ),
                        ),
                        errorText: _error,
                        errorMaxLines: 2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
