import 'package:flutter/material.dart';

import '../../models/roadmap_plan.dart';
import '../roadmap/active_journey_view.dart';
import '../roadmap/journey_step_screen.dart';
import 'diro_tour.dart';

/// Uses the reviewed plan locally. No journey or inventory writes are performed.
class PracticeJourneyScreen extends StatelessWidget {
  const PracticeJourneyScreen({
    super.key,
    required this.tour,
    required this.plan,
  });
  final DiroTour tour;
  final RoadmapPlan plan;

  void _openGuide(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => JourneyStepScreen(
          diroTour: tour,
          step:
              plan.steps
                  .where(
                    (step) => step.selected && step.type == 'government_id',
                  )
                  .firstOrNull ??
              plan.steps.last,
        ),
      ),
    );
  }

  Future<void> _options(BuildContext context) async {
    tour.advance('options');
    final removed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      builder: (dialogContext) => DiroTourHost(
        tour: tour,
        area: 'remove',
        onSkip: () => Navigator.of(dialogContext).pop(false),
        child: AlertDialog(
          title: const Text('Remove this practice journey?'),
          content: const Text(
            'This removes only the Passport example from this tour. Your saved journeys and documents stay the same.',
          ),
          actions: [
            DiroTarget(
              tour: tour,
              id: 'remove',
              child: TextButton(
                onPressed: () {
                  tour.advance('remove');
                  Navigator.of(dialogContext).pop(true);
                },
                child: const Text('Remove practice journey'),
              ),
            ),
          ],
        ),
      ),
    );
    if (context.mounted && (removed == true || !tour.active)) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) => DiroTourHost(
    tour: tour,
    area: 'active',
    onBack: () {
      if (tour.isAt('guideIntro')) {
        _openGuide(context);
      } else if (tour.current?.area != 'active') {
        Navigator.of(context).pop();
      }
    },
    onSkip: () => Navigator.of(context).popUntil((route) => route.isFirst),
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Practice ID Journey'),
        automaticallyImplyLeading: false,
        actions: [
          DiroTarget(
            tour: tour,
            id: 'options',
            child: IconButton(
              tooltip: 'ID Journey options',
              onPressed: () => _options(context),
              icon: const Icon(Icons.more_horiz_rounded),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            ActiveJourneyView(
              diroTour: tour,
              title: 'Philippine Passport',
              heroLayout: true,
              structured: plan.journeyVersion >= 2,
              steps: plan.steps,
              savedChoices: plan.savedChoices,
            ),
            const SizedBox(height: 16),
            DiroTarget(
              tour: tour,
              id: 'openStep',
              child: FilledButton(
                onPressed: () {
                  tour.advance('openStep');
                  _openGuide(context);
                },
                child: const Text('Open Passport application steps'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
