import '../../core/widgets/page_skeleton.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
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
  (String, int)? _selected;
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

  void _continue(GovernmentIdDetails record) {
    widget.diroTour?.advance('goalContinue');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ConfirmDocumentsScreen(
          targetIds: [record.name],
          targetCatalogIds: [if (record.recordType != 'document') record.id],
          targetDocumentIds: [if (record.recordType == 'document') record.id],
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
                  final loading =
                      snapshot.connectionState != ConnectionState.done;
                  if (snapshot.hasError) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                          child: _searchHeader(),
                        ),
                        Expanded(
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Unable to load ID journey candidates.',
                                ),
                                TextButton(
                                  onPressed: () => setState(() {
                                    _catalog = _loadCandidates();
                                  }),
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                  final records = snapshot.data ?? [];
                  final selected = records
                      .where(
                        (record) => (record.recordType, record.id) == _selected,
                      )
                      .firstOrNull;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!loading && widget.tutorial?.active == true)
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
                      Expanded(
                        child: _body(
                          context,
                          records,
                          loading: loading && !snapshot.hasData,
                        ),
                      ),
                      if (!widget.homeTutorialPreview)
                        _ContinueBar(
                          diroTour: widget.diroTour,
                          onContinue: selected == null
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

  Widget _searchHeader() => _SearchHeader(
    controller: _searchController,
    hasText: _search.isNotEmpty,
    onChanged: (value) => setState(() => _search = value.trim().toLowerCase()),
    onClear: _clearSearch,
  );

  Widget _body(
    BuildContext context,
    List<GovernmentIdDetails> records, {
    required bool loading,
  }) {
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
          _searchHeader(),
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
          selected: _selected == (record.recordType, record.id),
          enabled: !widget.homeTutorialPreview,
        ),
      ),
    );

    // The pinned header would leave little room for the list on short screens
    // or at large text, so there it scrolls away with the list.
    final compact =
        MediaQuery.textScalerOf(context).scale(1) >= 1.4 ||
        MediaQuery.sizeOf(context).height < 700;

    final list = RadioGroup<(String, int)>(
      groupValue: _selected,
      onChanged: (value) {
        setState(() => _selected = value);
        widget.diroTour?.advance('passport');
      },
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          if (compact) SliverToBoxAdapter(child: header),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            sliver: SliverList.list(
              children: loading
                  ? const [
                      PageSkeleton(
                        label: 'Loading ID options',
                        layout: SkeletonLayout.results,
                        showSectionHeadings: false,
                        scrollable: false,
                        padding: EdgeInsets.zero,
                      ),
                    ]
                  : [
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
      ),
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
  const _ContinueBar({required this.onContinue, this.diroTour});
  final DiroTour? diroTour;

  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RoadmapBottomBar(
      note: onContinue == null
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
    required this.enabled,
  });
  final GovernmentIdDetails record;
  final bool selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final document = record.recordType == 'document';
    final issuer = record.issuedBy?.trim();
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(
        width: selected ? 1.5 : 1,
        color: selected ? colors.primary : colors.outlineVariant,
      ),
    );
    return Material(
      color: selected
          ? colors.primary.withValues(alpha: dark ? .16 : .08)
          : colors.surfaceContainerLow,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: RadioListTile<(String, int)>(
        value: (record.recordType, record.id),
        enabled: enabled,
        selected: selected,
        controlAffinity: ListTileControlAffinity.trailing,
        activeColor: colors.primary,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        radioScaleFactor: 1.1,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        horizontalTitleGap: 12,
        minLeadingWidth: 42,
        minVerticalPadding: 12,
        titleAlignment: ListTileTitleAlignment.center,
        secondary: CatalogImage(
          url: record.imageUrl,
          size: 42,
          radius: 12,
          fallback: RoadmapRecordIcon(document: document),
        ),
        title: Text(
          record.name,
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          issuer == null || issuer.isEmpty
              ? (document ? 'Document' : 'Government ID')
              : issuer,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
        ),
      ),
    );
  }
}
