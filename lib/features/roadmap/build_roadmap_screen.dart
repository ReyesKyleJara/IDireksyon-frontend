import '../../core/widgets/page_skeleton.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_motion.dart';
import '../../core/widgets/catalog_image.dart';
import '../ids/ids_screen.dart';
import 'confirm_documents_screen.dart';
import 'id_journey.dart';
import 'roadmap_widgets.dart';
import 'journey_tutorial.dart';
import '../tutorial/diro_tour.dart';
import '../../models/government_id.dart';
import '../../services/api_service.dart';

class BuildRoadmapScreen extends StatefulWidget {
  const BuildRoadmapScreen({
    super.key,
    this.existingJourneys = const [],
    this.loadIds,
    this.tutorial,
    this.homeTutorialPreview = false,
    this.diroTour,
  });
  final List<IdJourney> existingJourneys;
  final Future<List<GovernmentIdDetails>> Function()? loadIds;
  final JourneyTutorial? tutorial;
  final bool homeTutorialPreview;
  final DiroTour? diroTour;

  @override
  State<BuildRoadmapScreen> createState() => _BuildRoadmapScreenState();
}

class _BuildRoadmapScreenState extends State<BuildRoadmapScreen> {
  // A journey has one selected ID or document target.
  final _selected = <(String, int)>{};
  late Future<List<GovernmentIdDetails>> _catalog;
  final _searchController = TextEditingController();
  String _search = '';
  String _filter = 'All';

  @override
  void initState() {
    super.initState();
    _catalog = _loadCandidates();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<GovernmentIdDetails>> _loadCandidates() async {
    final journeyIds = {
      for (final journey in widget.existingJourneys)
        ...journey.targetCatalogIds,
    };
    final journeyDocuments = {
      for (final journey in widget.existingJourneys)
        ...journey.targetDocumentIds,
    };
    final records = widget.loadIds != null
        ? await widget.loadIds!()
        : (await Future.wait([
            ApiService.getGovernmentIds(),
            ApiService.getDocuments(),
          ])).expand((rows) => rows).toList();
    return records
        .where(
          (record) =>
              !(record.recordType == 'document'
                  ? journeyDocuments.contains(record.id)
                  : journeyIds.contains(record.id)) &&
              record.includeInSmartSequencing &&
              record.guidanceMode == 'guided' &&
              [
                'available',
                'limited_conditional',
              ].contains(record.applicationAvailability),
        )
        .toList();
  }

  void _continue(List<GovernmentIdDetails> records) {
    widget.diroTour?.advance('goalContinue');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ConfirmDocumentsScreen(
          targetIds: [for (final record in records) record.name],
          targetCatalogIds: [
            for (final record in records)
              if (record.recordType != 'document') record.id,
          ],
          targetDocumentIds: [
            for (final record in records)
              if (record.recordType == 'document') record.id,
          ],
          existingJourneys: widget.existingJourneys,
          tutorial: widget.tutorial,
          diroTour: widget.diroTour,
        ),
      ),
    );
  }

  void _openDirectory() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(body: const IdsScreen(showBack: true)),
      ),
    );
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _search = '');
  }

  @override
  Widget build(BuildContext context) => DiroTourHost(
    tour: widget.diroTour,
    area: 'build',
    onSkip: () => Navigator.of(context).popUntil((route) => route.isFirst),
    child: _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: FutureBuilder<List<GovernmentIdDetails>>(
                future: _catalog,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const PageSkeleton(
                      label: 'Loading ID options',
                      layout: SkeletonLayout.roadmapSelection,
                    );
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Unable to load ID journey candidates.'),
                          TextButton(
                            onPressed: () => setState(() {
                              _catalog = _loadCandidates();
                            }),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    );
                  }
                  final records = snapshot.data ?? [];
                  final selected = [
                    for (final key in _selected)
                      ...records.where((r) => (r.recordType, r.id) == key),
                  ];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.tutorial?.active == true)
                        JourneyTutorialBanner(
                          tutorial: widget.tutorial!,
                          message: records.isEmpty
                              ? 'There are no available goals right now. Try again later or skip this tutorial.'
                              : records.any(
                                  (r) =>
                                      r.name.toLowerCase().contains('passport'),
                                )
                              ? 'Let’s use the Philippine Passport as an example. Select it below, then tap Continue.'
                              : 'The passport is not available in this list right now. Choose an available ID or document, then tap Continue.',
                        ),
                      Expanded(child: _body(context, records)),
                      if (!widget.homeTutorialPreview)
                        _ContinueBar(
                          diroTour: widget.diroTour,
                          selected: selected,
                          onContinue: selected.isEmpty
                              ? null
                              : () => _continue(selected),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, List<GovernmentIdDetails> records) {
    bool isDocument(GovernmentIdDetails r) => r.recordType == 'document';
    final mixed = records.any(isDocument) && records.any((r) => !isDocument(r));
    final visible = records
        .where(
          (record) =>
              record.name.toLowerCase().contains(_search) &&
              (_filter == 'All' ||
                  (_filter == 'Documents') == isDocument(record)),
        )
        .toList();
    final ids = visible.where((r) => !isDocument(r)).toList();
    if (widget.tutorial?.active == true || widget.diroTour?.active == true) {
      ids.sort((a, b) {
        final aPassport = a.name.toLowerCase().contains('passport');
        final bPassport = b.name.toLowerCase().contains('passport');
        return aPassport == bPassport ? 0 : (aPassport ? -1 : 1);
      });
    }
    final documents = visible.where(isDocument).toList();
    final grouped = ids.isNotEmpty && documents.isNotEmpty;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SearchHeader(
            controller: _searchController,
            hasText: _search.isNotEmpty,
            onChanged: (value) =>
                setState(() => _search = value.trim().toLowerCase()),
            onClear: _clearSearch,
          ),
          if (mixed) ...[
            const SizedBox(height: 14),
            _FilterChips(
              value: _filter,
              onChanged: (value) => setState(() => _filter = value),
            ),
          ],
        ],
      ),
    );

    Widget row(GovernmentIdDetails record) => DiroTarget(
      tour: record.name.toLowerCase().contains('passport')
          ? widget.diroTour
          : null,
      id: 'passport',
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _TargetRow(
          record: record,
          selected: _selected.contains((record.recordType, record.id)),
          onTap: widget.homeTutorialPreview
              ? null
              : () => setState(() {
                  final key = (record.recordType, record.id);
                  if (widget.diroTour?.active == true ||
                      !_selected.remove(key)) {
                    _selected
                      ..clear()
                      ..add(key);
                  }
                  widget.diroTour?.advance('passport');
                }),
        ),
      ),
    );

    // The pinned header would leave little room for the list on short screens
    // or at large text, so there it scrolls away with the list.
    final compact =
        MediaQuery.textScalerOf(context).scale(1) >= 1.4 ||
        MediaQuery.sizeOf(context).height < 700;

    final list = CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (compact) SliverToBoxAdapter(child: header),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          sliver: SliverList.list(
            children: [
              if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    records.isEmpty
                        ? 'No acquisition targets are currently available for ID journey planning.'
                        : 'No matching IDs or documents.',
                    textAlign: TextAlign.center,
                  ),
                ),
              if (grouped) const _GroupLabel('Government IDs'),
              ...ids.map(row),
              if (grouped) const _GroupLabel('Documents', top: 10),
              ...documents.map(row),
              const SizedBox(height: 8),
              RoadmapDirectoryCard(onTap: _openDirectory),
            ],
          ),
        ),
      ],
    );

    if (compact) return list;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(child: list),
      ],
    );
  }
}

/// The page title and search, on the same navy card as the Roadmap banner.
class _SearchHeader extends StatelessWidget {
  const _SearchHeader({
    required this.controller,
    required this.hasText,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool hasText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final noBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    );
    return RoadmapStepHeader(
      step: 'STEP 1 OF 3',
      title: 'Build My ID Journey',
      subtitle: 'Choose the ID or document you want to get.',
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(color: colors.onSurface, fontSize: 14),
        cursorColor: colors.primary,
        decoration: InputDecoration(
          hintText: 'Search IDs or documents',
          hintStyle: TextStyle(color: colors.onSurfaceVariant, fontSize: 14),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: colors.onSurfaceVariant,
          ),
          suffixIcon: hasText
              ? IconButton(
                  tooltip: 'Clear search',
                  onPressed: onClear,
                  icon: Icon(
                    Icons.close_rounded,
                    color: colors.onSurfaceVariant,
                  ),
                )
              : null,
          filled: true,
          fillColor: colors.surface,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
          border: noBorder,
          enabledBorder: noBorder,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppTheme.accentGold, width: 2),
          ),
        ),
      ),
    );
  }
}

/// All / IDs / Documents, styled like IDirectory's filters.
class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final filter in const ['All', 'IDs', 'Documents'])
          ChoiceChip(
            label: Text(
              filter,
              style: TextStyle(
                fontSize: 13,
                fontWeight: value == filter ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            selected: value == filter,
            showCheckmark: false,
            selectedColor: colors.primary,
            backgroundColor: colors.brightness == Brightness.dark
                ? colors.surfaceContainer
                : Colors.white,
            labelStyle: TextStyle(
              color: value == filter
                  ? colors.onPrimary
                  : colors.onSurfaceVariant,
            ),
            side: BorderSide(
              color: value == filter
                  ? colors.primary
                  : colors.brightness == Brightness.dark
                  ? colors.outlineVariant.withValues(alpha: .35)
                  : const Color(0xFFE3ECF7),
            ),
            shape: const StadiumBorder(),
            onSelected: (_) => onChanged(filter),
          ),
      ],
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.label, {this.top = 0});

  final String label;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _ContinueBar extends StatelessWidget {
  const _ContinueBar({
    required this.selected,
    required this.onContinue,
    this.diroTour,
  });
  final DiroTour? diroTour;

  final List<GovernmentIdDetails> selected;
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RoadmapBottomBar(
      note: selected.isEmpty
          ? Text(
              'Select an ID or document to continue',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: colors.onSurfaceVariant,
              ),
            )
          : null,
      action: DiroTarget(
        tour: diroTour,
        id: 'goalContinue',
        child: ElevatedButton(
          onPressed: onContinue,
          style: roadmapPrimaryButtonStyle(context),
          child: const Text('Continue'),
        ),
      ),
    );
  }
}

class _TargetRow extends StatelessWidget {
  const _TargetRow({
    required this.record,
    required this.selected,
    required this.onTap,
  });
  final GovernmentIdDetails record;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final document = record.recordType == 'document';
    final issuer = record.issuedBy?.trim();
    final shape = BorderRadius.circular(16);
    return Semantics(
      selected: selected,
      checked: selected,
      child: Material(
        color: selected
            ? colors.primary.withValues(alpha: dark ? .14 : .07)
            : dark
            ? colors.surfaceContainer
            : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: BorderSide(
            width: selected ? 1.5 : 1,
            color: selected
                ? colors.primary
                : dark
                ? colors.outlineVariant.withValues(alpha: .35)
                : const Color(0xFFE3ECF7),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: MotionInkWell(
          onTap: onTap,
          borderRadius: shape,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                CatalogImage(
                  url: record.imageUrl,
                  size: 42,
                  radius: 12,
                  fallback: RoadmapRecordIcon(document: document),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.name,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        issuer == null || issuer.isEmpty
                            ? (document ? 'Document' : 'Government ID')
                            : issuer,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
