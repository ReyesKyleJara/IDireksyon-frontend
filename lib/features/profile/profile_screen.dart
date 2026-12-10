import '../../core/widgets/app_dialog.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_error_dialog.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/auth/auth_service.dart';
import '../../core/profile/profile_avatar.dart';
import '../../core/widgets/page_header.dart';

import 'account_details_screen.dart';
import 'password_security_screen.dart';
import 'my_ids_documents_screen.dart';
import 'about_idireksyon_screen.dart';
import 'help_faq_screen.dart';
import 'privacy_policy_screen.dart';
import 'terms_of_service_screen.dart';
import 'notification_settings_screen.dart';
import '../tutorial/diro_tour.dart';
import '../home/home_art.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.onOpenJourneys,
    this.onRestartTutorial,
    this.onRestartJourneyTutorial,
    this.onRestartDirectoryTutorial,
    this.onRestartProfileTutorial,
    this.diroTour,
  });

  final VoidCallback? onOpenJourneys;
  final VoidCallback? onRestartTutorial;
  final VoidCallback? onRestartJourneyTutorial;
  final VoidCallback? onRestartDirectoryTutorial;
  final VoidCallback? onRestartProfileTutorial;
  final DiroTour? diroTour;

  static const Color primaryBlue = Color(0xFF1E3A8A);

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _loggingOut = false;
  bool _confirmingLogout = false;

  // PERSONAL INFORMATION
  Future<void> _openAccountDetails() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AccountDetailsScreen()),
    );

    if (mounted) {
      setState(() {});
    }
  }

  // PASSWORD & SECURITY
  Future<void> _openPasswordSecurity() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PasswordSecurityScreen()),
    );
  }

  // DOCUMENT INVENTORY
  Future<void> _openInventory() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            MyIdsDocumentsScreen(onOpenJourneys: widget.onOpenJourneys),
      ),
    );

    if (mounted) {
      setState(() {});
    }
  }

  // HELP & FAQS
  Future<void> _openHelpFaq() async {
    final restart = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => HelpFaqScreen(
          canRestartTutorial: widget.onRestartTutorial != null,
          canRestartJourneyTutorial: widget.onRestartJourneyTutorial != null,
          canRestartDirectoryTutorial:
              widget.onRestartDirectoryTutorial != null,
          canRestartProfileTutorial: widget.onRestartProfileTutorial != null,
        ),
      ),
    );
    if (!mounted) return;
    if (restart == 'home') widget.onRestartTutorial?.call();
    if (restart == 'journey') widget.onRestartJourneyTutorial?.call();
    if (restart == 'directory') widget.onRestartDirectoryTutorial?.call();
    if (restart == 'profile') widget.onRestartProfileTutorial?.call();
  }

  // ABOUT IDIREKSYON
  void _openAbout() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AboutIDireksyonScreen()),
    );
  }

  // PRIVACY POLICY
  void _openPrivacyPolicy() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
    );
  }

  // TERMS OF SERVICE
  void _openTermsOfService() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TermsOfServiceScreen()),
    );
  }

  // LOGOUT
  Future<void> _confirmLogout() async {
    // A second tap can land before the dialog's barrier is on screen.
    if (_loggingOut || _confirmingLogout) return;
    _confirmingLogout = true;

    try {
      final shouldLogout = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final colors = Theme.of(dialogContext).colorScheme;

          return AppDialog(
            title: const Text(
              'Log out of IDireksyon?',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            content: Text(
              "You'll need to sign in again to access your account.",
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: colors.onSurfaceVariant,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                style: TextButton.styleFrom(
                  foregroundColor: colors.onSurfaceVariant,
                ),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Log out'),
              ),
            ],
          );
        },
      );

      if (!mounted || shouldLogout != true) return;

      await _logout();
    } finally {
      _confirmingLogout = false;
    }
  }

  Future<void> _logout() async {
    if (_loggingOut) return;

    setState(() => _loggingOut = true);

    // Clearing the session makes the shell rebuild its tabs, which can dispose
    // this page before this method finishes. Navigation has to happen anyway,
    // so it cannot depend on this page's context.
    final navigator = Navigator.of(context);

    String? message;

    try {
      await AuthService.instance.logoutWithoutWaiting();
    } on AuthException catch (error) {
      // Only local cleanup can fail here; the server call is best effort.
      message = error.message;
    }

    if (!navigator.mounted) return;

    navigator.pushNamedAndRemoveUntil('/login', (_) => false);

    if (message != null) {
      showAppError(navigator.context, message);
    }
  }

  @override
  Widget build(BuildContext context) => DiroTourHost(
    tour: widget.diroTour,
    area: 'profile',
    child: _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = colors.onSurfaceVariant;
    final topInset = MediaQuery.paddingOf(context).top;

    final content = Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: _loggingOut,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.pageGutter,
              0,
              AppTheme.pageGutter,
              24,
            ),
            children: [
              AnimatedBuilder(
                animation: AuthService.instance,
                builder: (context, _) {
                  final user = AuthService.instance.user;
                  final name = (user?['name'] ?? 'Your account').toString();
                  final contact =
                      (user?['email'] ??
                              user?['phone'] ??
                              'No contact information')
                          .toString();
                  final barangay =
                      user?['barangay_name'] as String? ??
                      (user?['barangay_id'] == null
                          ? 'Barangay not set'
                          : 'Barangay details unavailable');
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 145,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              left: -AppTheme.pageGutter,
                              right: -AppTheme.pageGutter,
                              top: 0,
                              child: ClipPath(
                                clipper: _ProfileHeaderClipper(),
                                child: SizedBox(
                                  width: double.infinity,
                                  height: _ProfileHeaderPainter.headerHeight,
                                  child: CustomPaint(
                                    painter: _ProfileHeaderPainter(topInset),
                                    child: const Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        AppTheme.pageGutter,
                                        AppTheme.pageTop,
                                        AppTheme.pageGutter,
                                        0,
                                      ),
                                      child: Align(
                                        alignment: Alignment.topLeft,
                                        child: PageHeader(
                                          'Profile',
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 0,
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: colors.surface,
                                  shape: BoxShape.circle,
                                ),
                                child: ProfileAvatar(
                                  size: 76,
                                  homeStyle: true,
                                  name: user?['name'] as String?,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                    color: colors.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  contact,
                                  style: TextStyle(fontSize: 13, color: muted),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: colors.primary.withValues(
                                          alpha: .1,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(
                                        Icons.location_on_rounded,
                                        size: 14,
                                        color: colors.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        barangay,
                                        key: const ValueKey('profile-barangay'),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Align(
                              alignment: Alignment.topRight,
                              heightFactor: 1,
                              child: FilledButton(
                                onPressed: _openAccountDetails,
                                style: FilledButton.styleFrom(
                                  backgroundColor:
                                      colors.brightness == Brightness.dark
                                      ? colors.surfaceContainerHighest
                                      : Colors.white,
                                  foregroundColor: colors.onSurface,
                                  elevation: 1,
                                  shape: const StadiumBorder(),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                ),
                                child: const Text(
                                  'Edit Profile',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 22),
              Material(
                color: colors.brightness == Brightness.dark
                    ? colors.surfaceContainerHighest
                    : Colors.white,
                elevation: 2,
                shadowColor: const Color(0xFF7895BE).withValues(alpha: .3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: BorderSide(
                    color: colors.brightness == Brightness.dark
                        ? Colors.transparent
                        : const Color(0xFFDCE7F5),
                  ),
                ),
                child: InkWell(
                  onTap: _openInventory,
                  borderRadius: BorderRadius.circular(22),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(
                            Icons.folder_outlined,
                            color: colors.primary,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'My IDs & Docs',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: colors.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Manage your IDs and documents.',
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // MY ACCOUNT
              _heading('MY ACCOUNT', muted),
              _group(colors, [
                _entry(
                  Icons.person_outline_rounded,
                  'Personal information',
                  _openAccountDetails,
                  tourId: 'profileDetails',
                ),
                _entry(
                  Icons.lock_outline_rounded,
                  'Password & security',
                  _openPasswordSecurity,
                ),
                _entry(
                  Icons.notifications_none_rounded,
                  'Notification settings',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NotificationSettingsScreen(),
                    ),
                  ),
                ),
              ]),

              // HELP & INFORMATION
              _heading('HELP & INFORMATION', muted),
              _group(colors, [
                _entry(
                  Icons.help_outline_rounded,
                  'Help & FAQs',
                  _openHelpFaq,
                  tourId: 'help',
                ),
                _entry(
                  Icons.info_outline_rounded,
                  'About IDireksyon',
                  _openAbout,
                ),
                _entry(
                  Icons.privacy_tip_outlined,
                  'Privacy Policy',
                  _openPrivacyPolicy,
                ),
                _entry(
                  Icons.article_outlined,
                  'Terms of Service',
                  _openTermsOfService,
                ),
              ]),

              const SizedBox(height: 24),

              // LOG OUT
              OutlinedButton.icon(
                onPressed: _loggingOut ? null : _confirmLogout,
                icon: const Icon(Icons.logout_rounded, size: 19),
                label: Text(
                  _loggingOut ? 'Logging out…' : 'Log out',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: ProfileScreen.primaryBlue,
                  backgroundColor: colors.surface,
                  minimumSize: const Size.fromHeight(52),
                  side: BorderSide(color: colors.outlineVariant, width: 1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),

              const SizedBox(height: 15),

              Text(
                'IDireksyon',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.statusBarFor(theme.brightness).copyWith(
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Stack(
        children: [
          content,
          if (topInset > 0)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: topInset,
              child: ClipRect(
                key: const ValueKey('profile-status-background'),
                child: CustomPaint(
                  painter: _ProfileHeaderPainter(topInset, statusBarOnly: true),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // SECTION HEADING
  Widget _heading(String title, Color muted) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 26, 2, 12),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          color: muted,
        ),
      ),
    );
  }

  // PROFILE MENU ENTRY
  _ProfileEntry _entry(
    IconData icon,
    String label,
    VoidCallback onTap, {
    String? tourId,
  }) {
    return _ProfileEntry(icon, label, onTap, tourId: tourId);
  }

  // GROUPED SETTINGS
  Widget _group(ColorScheme colors, List<_ProfileEntry> entries) {
    return Material(
      color: colors.brightness == Brightness.dark
          ? colors.surfaceContainerHigh
          : Colors.white,
      elevation: 1,
      shadowColor: AppTheme.cardShadow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: colors.brightness == Brightness.dark
              ? Colors.transparent
              : const Color(0xFFDCE7F5),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            DiroTarget(
              tour: entries[i].tourId == null ? null : widget.diroTour,
              id: entries[i].tourId ?? '',
              child: InkWell(
                onTap: entries[i].onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 18,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        entries[i].icon,
                        size: 21,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Text(
                          entries[i].label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),

            if (i != entries.length - 1)
              Divider(
                height: 1,
                thickness: 0.6,
                indent: 52,
                endIndent: 16,
                color: colors.outlineVariant,
              ),
          ],
        ],
      ),
    );
  }
}

// PROFILE ENTRY MODEL
class _ProfileEntry {
  const _ProfileEntry(this.icon, this.label, this.onTap, {this.tourId});
  final String? tourId;

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _ProfileHeaderClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height * .66)
    ..cubicTo(
      size.width * .76,
      size.height * 1.02,
      size.width * .50,
      size.height * 1.01,
      size.width * .27,
      size.height * .89,
    )
    ..cubicTo(
      size.width * .15,
      size.height * .82,
      size.width * .07,
      size.height * .82,
      0,
      size.height * .93,
    )
    ..close();

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _ProfileHeaderPainter extends CustomPainter {
  const _ProfileHeaderPainter(this.topInset, {this.statusBarOnly = false});

  static const headerHeight = 120.0;
  final double topInset;
  final bool statusBarOnly;

  @override
  void paint(Canvas canvas, Size size) {
    // Both sections paint against the same gradient and artwork coordinates.
    canvas.save();
    if (statusBarOnly) canvas.translate(0, topInset);
    final bounds = Rect.fromLTWH(
      0,
      -topInset,
      size.width,
      headerHeight + topInset,
    );
    canvas.drawRect(
      bounds,
      Paint()..shader = homeBannerGradient.createShader(bounds),
    );
    final paint = Paint()..color = Colors.white.withValues(alpha: .08);
    canvas.drawOval(
      Rect.fromLTWH(
        size.width * .42,
        -headerHeight * 1.1,
        size.width * .55,
        headerHeight * 1.7,
      ),
      paint,
    );
    canvas.drawOval(
      Rect.fromLTWH(
        size.width * .62,
        -headerHeight * .1,
        size.width * .6,
        headerHeight * 2,
      ),
      paint,
    );
    canvas.drawOval(
      Rect.fromLTWH(
        -size.width * .12,
        -headerHeight * .45,
        size.width * .55,
        headerHeight * 1.8,
      ),
      Paint()..color = const Color(0xFF0043A5).withValues(alpha: .13),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ProfileHeaderPainter oldDelegate) =>
      oldDelegate.topInset != topInset ||
      oldDelegate.statusBarOnly != statusBarOnly;
}
