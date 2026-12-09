import '../../core/widgets/app_error_dialog.dart';

import 'package:flutter/material.dart';

import 'active_journey_screen.dart';
import '../../core/auth/auth_service.dart';
import 'id_journey.dart';
import 'roadmap_plan_panel.dart';
import 'roadmap_widgets.dart';
import '../../models/roadmap_plan.dart';
import 'suggested_journey_view.dart';
import 'journey_tutorial.dart';
import '../tutorial/diro_tour.dart';
import '../tutorial/practice_journey_screen.dart';

class SuggestedRoadmapScreen extends StatefulWidget {
  const SuggestedRoadmapScreen({
    super.key,
    this.targetIds = const ['Passport ID'],
    this.targetCatalogIds = const [],
    this.targetDocumentIds = const [],
    this.ownedItems = const [],
    this.existingJourneys = const [],
    this.tutorial,
    this.diroTour,
  });
  final List<String> targetIds;
  final List<int> targetCatalogIds;
  final List<int> targetDocumentIds;
  final List<String> ownedItems;
  final List<IdJourney> existingJourneys;
  final JourneyTutorial? tutorial;
  final DiroTour? diroTour;

  @override
  State<SuggestedRoadmapScreen> createState() => _SuggestedRoadmapScreenState();

  static const primaryBlue = Color(0xFF12499A);
}

class _SuggestedRoadmapScreenState extends State<SuggestedRoadmapScreen> {
  RoadmapPlan? _plan;
  bool _saving = false;
  List<String> get targetIds => widget.targetIds;
  List<int> get targetCatalogIds => widget.targetCatalogIds;
  List<String> get ownedItems => widget.ownedItems;
  List<IdJourney> get existingJourneys => widget.existingJourneys;
  String get _goalTitle => targetIds
      .map((name) => name == 'Passport ID' ? 'Philippine Passport' : name)
      .join(' + ');
  bool get _usesPlan =>
      targetCatalogIds.isNotEmpty || widget.targetDocumentIds.isNotEmpty;

  bool get _canConfirm =>
      !_saving &&
      (widget.diroTour?.active == true
          ? _plan != null
          : (!_usesPlan || (_plan?.blocked == false && !_nothingToDo)));

  /// True once the plan shows there is nothing left to obtain.
  bool get _nothingToDo =>
      _plan != null && _plan!.steps.every((step) => step.alreadyOwned);

  Future<void> _confirm() async {
    if (!_canConfirm) return;
    if (widget.diroTour?.isAt('confirm') == true && _plan != null) {
      widget.diroTour!.advance('confirm');
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              PracticeJourneyScreen(tour: widget.diroTour!, plan: _plan!),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final journey = IdJourney.fromJson(
        await AuthService.instance.saveJourney(
          targetCatalogIds,
          widget.targetDocumentIds,
        ),
      );
      if (!mounted) return;
      if (widget.tutorial?.active == true) {
        await widget.tutorial!.resumeAfterCreation();
      }
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => JourneyLoadingScreen(
            journey: journey,
            existingJourneys: existingJourneys
                .where((item) => item.id != journey.id)
                .toList(),
          ),
        ),
      );
    } on AuthException catch (error) {
      if (mounted) {
        showAppError(context, error.message);
      }
    } on FormatException {
      if (mounted) {
        showAppError(
          context,
          'The server returned unexpected journey data. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => DiroTourHost(
    tour: widget.diroTour,
    area: 'suggested',
    onSkip: () => Navigator.of(context).popUntil((route) => route.isFirst),
    child: _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        toolbarHeight: 48,
        backgroundColor: const Color(0xFF12376D),
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.tutorial?.active == true)
              JourneyTutorialBanner(
                tutorial: widget.tutorial!,
                message: 'This suggested order uses your goals, available documents, and requirements. Review the steps and choices, then confirm when you are ready.',
              ),
            Expanded(
              child: SingleChildScrollView(
                child: Stack(
                  children: [
                    const Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 150,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFF12376D), Color(0xFF1D4F86)],
                          ),
                          borderRadius: BorderRadius.only(
                            bottomLeft: Radius.circular(18),
                            bottomRight: Radius.circular(18),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Suggested Journey',
                            style: TextStyle(
                              fontSize: 26,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            targetIds.length > 1
                                ? 'A recommended sequence for your selected IDs and documents.'
                                : 'A recommended sequence for your ${targetIds.firstOrNull ?? 'ID'} application.',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: Colors.white.withValues(alpha: .84),
                            ),
                          ),
                          const SizedBox(height: 20),
                          if (_usesPlan)
                            RoadmapPlanPanel(
                              targetIds: targetCatalogIds,
                              targetDocumentIds: widget.targetDocumentIds,
                              guidedPresentation: true,
                              startFresh: widget.diroTour?.active != true,
                              onPlan: (plan) {
                                if (mounted) setState(() => _plan = plan);
                              },
                            )
                          else ...[
                            RoadmapGoalCard(
                              title: _goalTitle,
                              showProgress: false,
                              stepCount: targetIds.length,
                            ),
                            const SizedBox(height: 16),
                            for (var i = 0; i < targetIds.length; i++)
                              SuggestedJourneyStep(
                                number: i + 1,
                                name: targetIds[i] == 'Passport ID'
                                    ? 'Philippine Passport'
                                    : targetIds[i],
                                isGoal: true,
                                isLast: i == targetIds.length - 1,
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            RoadmapBottomBar(
              note: _nothingToDo
                  ? Text(
                      'You already have everything in this ID journey.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                      ),
                    )
                  : null,
              action: DiroTarget(
                tour: widget.diroTour,
                id: 'confirm',
                child: ElevatedButton(
                  onPressed: _canConfirm ? _confirm : null,
                  style: roadmapPrimaryButtonStyle(context),
                  child: const Text('Confirm Suggested Journey'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PsaBirthCertificateGuideScreen extends StatelessWidget {
  const PsaBirthCertificateGuideScreen({super.key});

  static const primaryBlue = Color(0xFF12499A);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Icon(Icons.arrow_back_rounded, color: colors.primary),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PSA Birth Certificate Guide',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: colors.onSurface,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Step 1 of 4 • Ensure you have copy of birth certificate',
                style: TextStyle(
                  fontSize: 12,
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 14,
                ),
                decoration: BoxDecoration(
                  color: primaryBlue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: primaryBlue.withValues(alpha: 0.2)),
                ),
                child: Text(
                  'Required for Passport',
                  style: TextStyle(
                    color: primaryBlue,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                decoration: BoxDecoration(
                  color: colors.brightness == Brightness.dark
                      ? colors.surfaceContainer
                      : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  children: [
                    _GuideBulletRow(
                      icon: Icons.account_balance_outlined,
                      title: 'Request from the official PSA channel',
                      detail: 'Secure and official. Avoid fliers and unauthorized agents.',
                    ),
                    const SizedBox(height: 18),
                    _GuideBulletRow(
                      icon: Icons.person_outline,
                      title: 'Prepare your personal details',
                      detail: 'Full name, date of birth, place of birth, and parent\'s full names are usually required.',
                    ),
                    const SizedBox(height: 18),
                    _GuideBulletRow(
                      icon: Icons.security_outlined,
                      title: 'Ensure the document is legible & authentic',
                      detail: 'Full name, date of birth, place of birth, and parent\'s full names are usually required.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'If you don’t have it yet',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              _InfoLinkRow(
                label: 'PSA Serbilis',
                subtitle: 'Request your PSA Birth Certificate online',
                icon: Icons.open_in_new_rounded,
              ),
              const SizedBox(height: 10),
              _InfoLinkRow(
                label: 'PSAHelpline.ph',
                subtitle: 'Check requirements and get support',
                icon: Icons.open_in_new_rounded,
              ),
              const SizedBox(height: 22),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 14,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tips',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _ChecklistItem(text: 'Print 2-3 copies'),
                    _ChecklistItem(
                      text: 'Keep the original copy in a clear envelope.',
                    ),
                    _ChecklistItem(
                      text: 'Check that your full name and birth details are correct.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuideBulletRow extends StatelessWidget {
  const _GuideBulletRow({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF1FF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            color: PsaBirthCertificateGuideScreen.primaryBlue,
            size: 18,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoLinkRow extends StatelessWidget {
  const _InfoLinkRow({
    required this.label,
    required this.subtitle,
    required this.icon,
  });

  final String label;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.brightness == Brightness.dark
            ? colors.surfaceContainer
            : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            icon,
            color: PsaBirthCertificateGuideScreen.primaryBlue,
            size: 18,
          ),
        ],
      ),
    );
  }
}

class _ChecklistItem extends StatelessWidget {
  const _ChecklistItem({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.check_circle_rounded,
            size: 18,
            color: PsaBirthCertificateGuideScreen.primaryBlue,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
