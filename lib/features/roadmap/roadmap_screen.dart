import 'journey_route_art.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'build_roadmap_screen.dart';
import 'roadmap_widgets.dart';
import 'journey_tutorial.dart';
import '../tutorial/diro_tour.dart';
import '../ids/ids_screen.dart';

class RoadmapScreen extends StatefulWidget {
  const RoadmapScreen({
    super.key,
    this.onOpenDirectory,
    this.offlineUpdated,
    this.tutorial,
    this.diroTour,
  });
  final VoidCallback? onOpenDirectory;
  final DateTime? offlineUpdated;
  final JourneyTutorial? tutorial;
  final DiroTour? diroTour;

  @override
  State<RoadmapScreen> createState() => _RoadmapScreenState();
}

class _RoadmapScreenState extends State<RoadmapScreen> {
  bool _showCompleted = false;

  void _openDirectory(BuildContext context) {
    if (widget.onOpenDirectory != null) {
      widget.onOpenDirectory!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(body: const IdsScreen(showBack: true)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DiroTourHost(
    tour: widget.diroTour,
    area: 'journey',
    child: _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          JourneyHeader(
            edgeToEdge: true,
            showTabs: false,
            showCompleted: _showCompleted,
            onChanged: (value) => setState(() => _showCompleted = value),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.pageGutter,
              0,
              AppTheme.pageGutter,
              24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.tutorial?.active == true) ...[
                  JourneyTutorialBanner(
                    tutorial: widget.tutorial!,
                    message: widget.offlineUpdated != null
                        ? 'Connect to the internet to start an ID journey.'
                        : _showCompleted
                        ? 'Completed journeys appear here. Switch to In Progress to start your first ID journey.'
                        : 'Let’s build your first ID journey. Tap Build My ID Journey to choose your goal.',
                    onGotIt: widget.offlineUpdated != null
                        ? widget.tutorial!.finish
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],
                if (_showCompleted)
                  const JourneyLogEmpty(
                    title: 'No completed journeys yet',
                    message: 'Journeys you finish will be saved here.',
                  )
                else ...[
                  _EmptyRoadmapBanner(
                    readOnly: widget.offlineUpdated != null,
                    tutorial: widget.tutorial,
                    diroTour: widget.diroTour,
                  ),
                  const SizedBox(height: AppTheme.sectionGap),
                  const Text(
                    'How it works',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  const RoadmapCard(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Column(
                        children: [
                          _StepRow(
                            number: 1,
                            title: 'Choose your goal',
                            detail: 'Pick the ID or document you want to get.',
                          ),
                          _StepRow(
                            number: 2,
                            title: 'Review what you have',
                            detail: 'Confirm the documents you already own.',
                          ),
                          _StepRow(
                            number: 3,
                            title: 'Follow your plan',
                            detail: 'Get your steps in the right order.',
                            last: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  RoadmapDirectoryCard(onTap: () => _openDirectory(context)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyRoadmapBanner extends StatelessWidget {
  const _EmptyRoadmapBanner({
    this.readOnly = false,
    this.tutorial,
    this.diroTour,
  });
  final bool readOnly;
  final JourneyTutorial? tutorial;
  final DiroTour? diroTour;

  @override
  Widget build(BuildContext context) {
    return RoadmapGradientCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showArt =
              constraints.maxWidth >= 320 &&
              MediaQuery.textScalerOf(context).scale(1) < 1.5;
          return Stack(
            children: [
              if (showArt)
                const Positioned(
                  right: 20,
                  top: 0,
                  bottom: 0,
                  child: ExcludeSemantics(child: JourneyRouteArt()),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(18, 20, showArt ? 126 : 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Narrow enough to break as "No active / Journey yet"
                    // and never leave "yet" alone on a line.
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: const Text(
                        'No active ID journey yet',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          height: 1.12,
                          letterSpacing: -.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Build a step-by-step plan for the IDs you need.',
                      style: TextStyle(
                        color: Color(0xFFD5E7FA),
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (!readOnly)
                      DiroTarget(
                        tour: diroTour,
                        id: 'build',
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppTheme.primaryBlue,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            diroTour?.advance('build');
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => BuildRoadmapScreen(
                                  tutorial: tutorial,
                                  diroTour: diroTour,
                                ),
                              ),
                            );
                          },
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  'Build My ID Journey',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              SizedBox(width: 10),
                              Icon(Icons.arrow_forward_rounded, size: 17),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A numbered stop, joined to the next one like the stops on a route.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.title,
    required this.detail,
    this.last = false,
  });

  final int number;
  final String title;
  final String detail;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$number',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: colors.outlineVariant.withValues(alpha: .6),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 4, bottom: last ? 0 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
