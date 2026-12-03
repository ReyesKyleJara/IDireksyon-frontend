import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../models/government_id.dart';
import '../../services/application_preparation.dart';

/// Detail readiness uses explicit application preparation, separate from Directory ownership scores.
class ApplicationPreparationCard extends StatefulWidget {
  const ApplicationPreparationCard({super.key, required this.record});
  final GovernmentIdDetails record;

  @override
  State<ApplicationPreparationCard> createState() =>
      _ApplicationPreparationCardState();
}

class _ApplicationPreparationCardState
    extends State<ApplicationPreparationCard> {
  late final AuthService _auth = AuthService.instance;
  ApplicationPreparation? _preparation;
  int _revision = -1, _inventoryRevision = -1, _generation = 0;
  String? _token;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _auth.addListener(_refresh);
    _refresh();
  }

  @override
  void didUpdateWidget(covariant ApplicationPreparationCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.record.id != widget.record.id ||
        oldWidget.record.recordType != widget.record.recordType) {
      unawaited(_load());
    }
  }

  void _refresh() {
    if (_revision == _auth.preparationRevision &&
        _inventoryRevision == _auth.inventoryRevision &&
        _token == _auth.token) {
      return;
    }
    _revision = _auth.preparationRevision;
    _inventoryRevision = _auth.inventoryRevision;
    _token = _auth.token;
    unawaited(_load());
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final record = widget.record;
    setState(() {
      _preparation = null;
      _loading = _token != null;
    });
    final trackable =
        record.requirementSets.firstOrNull?.groups.any(
          (group) =>
              group.conditionType == 'always' &&
              group.ways.any(
                (way) =>
                    way.requiredCount > 0 &&
                    way.items.any((item) => item.id != null),
              ),
        ) ??
        false;
    if (_token == null || !trackable) {
      setState(() => _loading = false);
      return;
    }
    try {
      final data = await _auth.getRequirementPreparation(
        record.recordType,
        record.id,
      );
      final preparation = ApplicationPreparation.fromJson(data);
      if (mounted && generation == _generation) {
        setState(() => _preparation = preparation);
      }
    } catch (_) {
      // An unavailable response must not be shown as zero preparation.
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _auth.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final set = widget.record.requirementSets.firstOrNull;
    final trackable =
        set?.groups.any(
          (group) =>
              group.conditionType == 'always' &&
              group.ways.any(
                (way) =>
                    way.requiredCount > 0 &&
                    way.items.any((item) => item.id != null),
              ),
        ) ??
        false;
    if (!trackable) return const SizedBox.shrink();
    final preparation = _preparation;
    final summary = preparation == null || set == null
        ? null
        : preparationSummary(set, preparation);
    return PreparationSummaryCard(
      key: const ValueKey('application-preparation-card'),
      summary: summary,
      message: _loading
          ? 'Loading saved checklist…'
          : _token == null
          ? 'Sign in to view your progress.'
          : 'Readiness is unavailable right now.',
    );
  }
}

/// Shared presentation of the same checklist readiness in both detail tabs.
class PreparationSummaryCard extends StatelessWidget {
  const PreparationSummaryCard({
    super.key,
    required this.summary,
    this.message,
    this.saving = false,
  });
  final PreparationSummary? summary;
  final String? message;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final summary = this.summary;
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          saving ? 'Saving…' : 'Application readiness',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          summary == null || summary.total == 0
              ? message ?? 'Readiness is unavailable right now.'
              : '${summary.complete} of ${summary.total} requirements prepared',
          style: const TextStyle(fontSize: 13),
        ),
      ],
    );
    final ring = summary == null || summary.total == 0
        ? null
        : SizedBox(
            width: 52,
            height: 52,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: summary.completion,
                    strokeWidth: 4,
                    strokeCap: StrokeCap.round,
                    color: summary.complete == summary.total
                        ? AppTheme.completedGreen
                        : AppTheme.accentGold,
                    backgroundColor: colors.outlineVariant.withValues(
                      alpha: .5,
                    ),
                    semanticsLabel: 'Application readiness',
                    semanticsValue: '${(summary.completion * 100).round()}%',
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: FittedBox(
                    child: Text(
                      '${(summary.completion * 100).round()}%',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.brightness == Brightness.dark
            ? colors.surfaceContainer
            : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.cardBorder(colors)),
        boxShadow: colors.brightness == Brightness.dark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .05),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (ring == null) return details;
          if (constraints.maxWidth < 230 ||
              MediaQuery.textScalerOf(context).scale(12) > 18) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [ring, const SizedBox(height: 12), details],
            );
          }
          return Row(
            children: [
              ring,
              Container(
                width: 1,
                height: 44,
                margin: const EdgeInsets.symmetric(horizontal: 14),
                color: AppTheme.cardBorder(colors),
              ),
              Expanded(child: details),
            ],
          );
        },
      ),
    );
  }
}
