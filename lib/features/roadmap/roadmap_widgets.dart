import '../../core/widgets/id_placeholder_icon.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_motion.dart';
import '../../core/widgets/frosted.dart';
import '../../models/roadmap_plan.dart';

/// Shown once per Roadmap screen: catalog guidance is not agency-verified.
class RoadmapSuggestionNotice extends StatelessWidget {
  const RoadmapSuggestionNotice({super.key});

  @override
  Widget build(BuildContext context) => Text(
    'Suggested based on currently available information. Confirm requirements with the issuing agency.',
    style: TextStyle(
      fontSize: 12,
      height: 1.4,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

/// Requirements the app cannot check, kept visible without becoming steps.
class RoadmapRequirementNotes extends StatelessWidget {
  const RoadmapRequirementNotes({super.key, required this.step});

  final RoadmapPlanStep step;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(
      fontSize: 12,
      height: 1.4,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final heading = muted.copyWith(fontWeight: FontWeight.w700);
    Widget section(String title, List<String> rows) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: heading),
          for (final row in rows) Text('• $row', style: muted),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (step.alsoNeeded.isNotEmpty)
          section('Also needed for this application', step.alsoNeeded),
        if (step.mayApply.isNotEmpty)
          section('May apply to you', step.mayApply),
      ],
    );
  }
}

/// Saved decisions, each of which can be cleared and chosen again.
class RoadmapSavedChoices extends StatelessWidget {
  const RoadmapSavedChoices({
    super.key,
    required this.choices,
    required this.onChange,
  });

  final List<Map<String, dynamic>> choices;
  final ValueChanged<Map<String, dynamic>>? onChange;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your saved choices',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                for (final choice in choices)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${choice['name']}'),
                    subtitle: Text('${choice['selected']}'),
                    trailing: TextButton(
                      onPressed: onChange == null
                          ? null
                          : () {
                              Navigator.pop(sheetContext);
                              onChange!(choice);
                            },
                      child: const Text('Change'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      icon: const Icon(Icons.tune_rounded, size: 18),
      label: Text('Edit choices (${choices.length})'),
    );
  }
}

/// True when the resident agrees to clear a saved choice.
Future<bool> confirmChangeChoice(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change this choice?'),
        content: const Text(
          'Your Roadmap will be updated so you can choose again. Steps you already completed stay saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Change'),
          ),
        ],
      ),
    ) ==
    true;

/// Same gradient, corners and shadow as Home's "Get started" banner.
class RoadmapGradientCard extends StatelessWidget {
  const RoadmapGradientCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryBlue.withValues(alpha: .18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppTheme.navy, Color(0xFF246AA5)],
            ),
          ),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: frostedBannerEdge,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Same surface as Home's cards and quick-action tiles.
class RoadmapCard extends StatelessWidget {
  const RoadmapCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return Material(
      color: dark ? colors.surfaceContainer : Colors.white,
      shape: AppTheme.cardShape(colors),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// The "Not sure what to apply for?" link to the ID Directory.
class RoadmapDirectoryCard extends StatelessWidget {
  const RoadmapDirectoryCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RoadmapCard(
      child: MotionInkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const _DirectoryBadge(),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Not sure what to apply for?',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Open ID Directory',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Home's ID Directory quick-action icon.
class _DirectoryBadge extends StatelessWidget {
  const _DirectoryBadge();

  @override
  Widget build(BuildContext context) {
    const tint = AppTheme.progressGold;
    final dark = Theme.of(context).colorScheme.brightness == Brightness.dark;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(tint, Colors.white, .18)!, tint],
          ),
          boxShadow: [
            BoxShadow(
              color: tint.withValues(alpha: dark ? .2 : .28),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: const SizedBox.square(
          dimension: 50,
          child: Icon(Icons.badge_rounded, color: Colors.white, size: 25),
        ),
      ),
    );
  }
}

/// The navy heading card used on each step of building a roadmap.
class RoadmapStepHeader extends StatelessWidget {
  const RoadmapStepHeader({
    super.key,
    required this.step,
    required this.title,
    required this.subtitle,
    this.child,
  });

  final String step, title, subtitle;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return RoadmapGradientCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              step,
              style: const TextStyle(
                color: Color(0xFFD5E7FA),
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.w800,
                height: 1.15,
                letterSpacing: -.4,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(
                color: Color(0xFFD5E7FA),
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
            if (child != null) ...[const SizedBox(height: 14), child!],
          ],
        ),
      ),
    );
  }
}

/// Stays on screen so the next step never has to be scrolled to.
class RoadmapBottomBar extends StatelessWidget {
  const RoadmapBottomBar({super.key, this.note, required this.action});

  final Widget? note;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FrostedSurface(
      opacity: .82,
      border: Border(top: BorderSide(color: AppTheme.cardBorder(colors))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.pageGutter,
            12,
            AppTheme.pageGutter,
            12,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note != null) ...[note!, const SizedBox(height: 8)],
              action,
            ],
          ),
        ),
      ),
    );
  }
}

ButtonStyle roadmapPrimaryButtonStyle(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return ElevatedButton.styleFrom(
    minimumSize: const Size.fromHeight(48),
    elevation: 0,
    backgroundColor: AppTheme.primaryBlue,
    foregroundColor: Colors.white,
    disabledBackgroundColor: colors.surfaceContainerHigh,
    disabledForegroundColor: colors.onSurfaceVariant,
    textStyle: const TextStyle(
      fontFamily: 'Google Sans',
      fontSize: 14,
      fontWeight: FontWeight.w700,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.controlRadius),
    ),
  );
}

/// Shared journey heading and status switch for empty and populated states.
class JourneyHeader extends StatelessWidget {
  const JourneyHeader({
    super.key,
    required this.showCompleted,
    required this.onChanged,
    this.inProgress = 0,
    this.completed = 0,
    this.illustrated = false,
  });
  final bool illustrated;
  final bool showCompleted;
  final ValueChanged<bool> onChanged;
  final int inProgress, completed;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFF123C78), Color(0xFF2869B2)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'My ID Journey',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Track your progress and get to the IDs you need.',
                style: TextStyle(
                  color: Color(0xFFE2EEFF),
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              JourneyStatusTabs(
                showCompleted: showCompleted,
                inProgress: inProgress,
                completed: completed,
                onChanged: onChanged,
                onBlue: true,
              ),
            ],
          ),
        ),
        if (illustrated)
          const _JourneyIllustration()
        else
          const SizedBox(height: 20),
      ],
    ),
  );
}

class _JourneyIllustration extends StatelessWidget {
  const _JourneyIllustration();
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 125,
    child: Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _JourneyCurve(Theme.of(context).scaffoldBackgroundColor),
          ),
        ),
        Positioned(
          left: 75,
          bottom: 12,
          child: Transform.rotate(
            angle: -.04,
            child: Container(
              width: 108,
              height: 68,
              decoration: BoxDecoration(
                color: const Color(0xFF77A8E0),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .18),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 94,
          bottom: 27,
          child: Transform.rotate(
            angle: -.04,
            child: Container(
              width: 110,
              height: 70,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFE7F2FF), Color(0xFFB5D1F5)],
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .18),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Row(
                children: [
                  SizedBox(width: 7),
                  Icon(
                    Icons.account_circle_rounded,
                    size: 37,
                    color: Color(0xFF77A6DC),
                  ),
                  SizedBox(width: 5),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ArtLine(width: 43),
                        SizedBox(height: 6),
                        _ArtLine(width: 36),
                        SizedBox(height: 6),
                        _ArtLine(width: 24),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const Positioned(
          right: 49,
          bottom: 40,
          child: Icon(Icons.flag_rounded, size: 40, color: Color(0xFFFFBE32)),
        ),
        const Positioned(
          right: 82,
          bottom: 18,
          child: Icon(Icons.route_rounded, size: 45, color: Color(0xFF1766B6)),
        ),
      ],
    ),
  );
}

class _ArtLine extends StatelessWidget {
  const _ArtLine({required this.width});
  final double width;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: 5,
    decoration: BoxDecoration(
      color: const Color(0xFF8EB8E7),
      borderRadius: BorderRadius.circular(3),
    ),
  );
}

class _JourneyCurve extends CustomPainter {
  const _JourneyCurve(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height * .80)
      ..quadraticBezierTo(
        size.width * .5,
        -size.height * .20,
        size.width,
        size.height * .80,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_JourneyCurve oldDelegate) => oldDelegate.color != color;
}

/// Switches the journey log between ongoing and finished journeys.
class JourneyStatusTabs extends StatelessWidget {
  const JourneyStatusTabs({
    super.key,
    required this.showCompleted,
    required this.onChanged,
    this.inProgress = 0,
    this.completed = 0,
    this.onBlue = false,
  });

  final bool onBlue;
  final bool showCompleted;
  final ValueChanged<bool> onChanged;
  final int inProgress, completed;

  static String _label(String name, int count) =>
      count > 0 ? '$name ($count)' : name;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return SegmentedButton<bool>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
          value: false,
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_label('In Progress', inProgress)),
          ),
        ),
        ButtonSegment(
          value: true,
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_label('Completed', completed)),
          ),
        ),
      ],
      selected: {showCompleted},
      onSelectionChanged: (selection) => onChanged(selection.first),
      style: SegmentedButton.styleFrom(
        backgroundColor: onBlue
            ? const Color(0xFF2865A7)
            : (dark ? colors.surfaceContainer : Colors.white),
        foregroundColor: onBlue ? Colors.white : colors.onSurface,
        selectedBackgroundColor: onBlue
            ? Colors.white
            : colors.primaryContainer,
        selectedForegroundColor: onBlue
            ? const Color(0xFF123F80)
            : colors.onPrimaryContainer,
        side: BorderSide(
          color: onBlue ? Colors.white24 : AppTheme.cardBorder(colors),
        ),
      ),
    );
  }
}

/// Shown when a journey log tab has nothing in it.
class JourneyLogEmpty extends StatelessWidget {
  const JourneyLogEmpty({
    super.key,
    required this.title,
    required this.message,
  });

  final String title, message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RoadmapCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Column(
          children: [
            Icon(
              Icons.history_rounded,
              size: 40,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small rounded tile for a government ID or document.
class RoadmapRecordIcon extends StatelessWidget {
  const RoadmapRecordIcon({super.key, required this.document, this.size = 42});

  final bool document;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    // The same colors as Home's Document Inventory and ID Directory tiles.
    final tint = document
        ? colors.primary
        : (dark ? AppTheme.accentGold : AppTheme.progressGold);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: tint.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(size * .29),
        ),
        child: document
            ? Icon(Icons.description_rounded, color: tint, size: size * .52)
            : Center(
                child: IdPlaceholderIcon(color: tint, size: size * .52),
              ),
      ),
    );
  }
}
