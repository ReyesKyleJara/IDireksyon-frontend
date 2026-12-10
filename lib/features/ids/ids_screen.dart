import '../../core/widgets/id_placeholder_icon.dart';
import '../../core/widgets/page_skeleton.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_motion.dart';
import '../../core/widgets/catalog_image.dart';
import '../../core/widgets/page_header.dart';
import '../../models/government_id.dart';
import '../../services/api_service.dart';
import '../../services/requirement_readiness.dart';
import '../../services/checklist_readiness_summary.dart';
import '../../services/directory_suggestions.dart';
import '../roadmap/roadmap_widgets.dart';
import 'id_details_screen.dart';
import '../tutorial/diro_tour.dart';

class IdsScreen extends StatefulWidget {
  final bool documents;
  final String? initialFilter;
  // Pages opened from another page show a back arrow beside the title.
  final bool showBack;
  // An injected loader supplies the complete catalog in widget tests.
  final Future<List<GovernmentIdDetails>> Function()? loadIds;
  final Future<GovernmentIdDetails> Function(int)? loadDetail;
  // Typed loader also keeps same-number ID/document records distinct in tests.
  final Future<GovernmentIdDetails> Function(String, int)? loadRecordDetail;
  final Future<Map<String, dynamic>> Function()? loadInventory;

  const IdsScreen({
    super.key,
    this.documents = false,
    this.initialFilter,
    this.showBack = false,
    this.loadIds,
    this.loadDetail,
    this.loadRecordDetail,
    this.loadInventory,
    this.diroTour,
    this.refreshVersion = 0,
  });
  final DiroTour? diroTour;
  final int refreshVersion;

  @override
  State<IdsScreen> createState() => _IdsScreenState();
}

class _IdsScreenState extends State<IdsScreen> {
  late Future<List<GovernmentIdDetails>> _catalog;
  List<GovernmentIdDetails>? _lastCatalog;
  late final AuthService _auth;
  RequirementReadiness? _inventory;
  bool _inventoryLoading = false;
  int _inventoryRequest = 0;
  final _detailRequests = <(String, int), Future<GovernmentIdDetails>>{};
  final _candidateDetails = <(String, int), GovernmentIdDetails>{};
  int _revision = -1;
  String? _token;
  final _search = TextEditingController();
  String _filter = 'All';
  String? _category;

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter ?? (widget.documents ? 'Documents' : 'All');
    _catalog = _load();
    _auth = AuthService.instance;
    _auth.addListener(_refreshInventory);
    ApiService.offlineCatalogRevision.addListener(_offlineCatalogUpdated);
    _refreshInventory();
  }

  Future<List<GovernmentIdDetails>> _load() async {
    if (widget.loadIds != null) return widget.loadIds!();
    ApiService.usingOfflineCatalog.value = false;
    final catalogs = await Future.wait([
      ApiService.getGovernmentIds(),
      ApiService.getDocuments(),
    ]);
    if (!ApiService.usingOfflineCatalog.value) {
      unawaited(ApiService.refreshOfflineDirectory());
    }
    return catalogs.expand((rows) => rows).toList();
  }

  @override
  void didUpdateWidget(covariant IdsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) {
      _retry();
    }
  }

  void _refreshInventory() {
    final unchanged =
        _revision == _auth.inventoryRevision && _token == _auth.token;
    // A failed request is retryable on the next interaction, even without an
    // inventory revision. Successful and in-flight requests are not repeated.
    if (unchanged && (_inventory != null || _inventoryLoading)) return;
    _revision = _auth.inventoryRevision;
    _token = _auth.token;
    unawaited(_loadInventory());
  }

  Future<void> _loadInventory() async {
    final request = ++_inventoryRequest;
    _inventoryLoading = true;
    if (mounted) setState(() => _inventory = null);
    try {
      if (widget.loadInventory == null && _token == null) return;
      final data = await (widget.loadInventory?.call() ?? _auth.getInventory());
      final inventory = RequirementReadiness.fromInventory(data);
      if (mounted && request == _inventoryRequest) {
        setState(() => _inventory = inventory);
        unawaited(_loadCandidateDetails());
      }
    } catch (_) {
      // Missing personal readiness never prevents catalog browsing.
    } finally {
      if (request == _inventoryRequest) _inventoryLoading = false;
    }
  }

  List<GovernmentIdDetails> _candidates(List<GovernmentIdDetails> records) =>
      suggestionCandidates(records, _inventory);

  Future<GovernmentIdDetails> _detailFor(GovernmentIdDetails record) {
    final key = (record.recordType, record.id);
    return _detailRequests.putIfAbsent(key, () => _fetchDetail(record));
  }

  Future<GovernmentIdDetails> _fetchDetail(GovernmentIdDetails record) async {
    final key = (record.recordType, record.id);
    try {
      final detail = await Future.sync(
        () =>
            widget.loadRecordDetail?.call(record.recordType, record.id) ??
            widget.loadDetail?.call(record.id) ??
            (record.recordType == 'document'
                ? ApiService.getDocument(record.id)
                : ApiService.getGovernmentId(record.id)),
      );
      if (detail.id != record.id || detail.recordType != record.recordType) {
        throw const FormatException('Mismatched directory detail');
      }
      return detail;
    } catch (_) {
      _detailRequests.remove(key);
      rethrow;
    }
  }

  Future<void> _loadCandidateDetails() async {
    try {
      final catalogRequest = _catalog;
      final records = await catalogRequest;
      if (!mounted || _inventory == null || catalogRequest != _catalog) return;
      await Future.wait(
        _candidates(records).map((record) async {
          try {
            final detail = await _detailFor(record);
            if (mounted && catalogRequest == _catalog) {
              setState(
                () =>
                    _candidateDetails[(record.recordType, record.id)] = detail,
              );
            }
          } catch (_) {
            // One unavailable guide must not discard other useful suggestions.
          }
        }),
      );
    } catch (_) {
      // The catalog already owns its loading/error UI.
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_refreshInventory);
    ApiService.offlineCatalogRevision.removeListener(_offlineCatalogUpdated);
    _search.dispose();
    super.dispose();
  }

  ChecklistReadinessSummary? _readiness(GovernmentIdDetails record) =>
      suggestionReadiness(
        record,
        _candidateDetails[(record.recordType, record.id)],
        _inventory,
      );

  void _open(GovernmentIdDetails record) async {
    widget.diroTour?.advance('directoryPassport');
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => IdDetailsScreen(
          idName: record.name,
          governmentId: record.id,
          recordType: record.recordType,
          loadDetail: (_) => _detailFor(record),
          diroTour: widget.diroTour,
        ),
      ),
    );
    if (mounted) _refreshInventory();
  }

  IconData _icon(GovernmentIdDetails record) => record.recordType == 'document'
      ? Icons.description_outlined
      : Icons.recent_actors_outlined;

  /// The title of a single-category page; null on the main directory.
  String? get _categoryTitle => widget.documents
      ? 'Documents & Certifications'
      : widget.initialFilter == 'IDs'
      ? 'Government IDs'
      : null;

  Color get _border {
    final colors = Theme.of(context).colorScheme;
    return colors.brightness == Brightness.dark
        ? colors.outlineVariant.withValues(alpha: .35)
        : const Color(0xFFE3ECF7);
  }

  Color get _fill {
    final colors = Theme.of(context).colorScheme;
    return colors.brightness == Brightness.dark
        ? colors.surfaceContainer
        : Colors.white;
  }

  Widget _heading(String? title, [String? subtitle]) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Text(
            title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
        if (title != null && subtitle != null) const SizedBox(height: 4),
        if (subtitle != null)
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 13,
              height: 1.35,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    ),
  );

  Widget _iconTile(IconData icon, {double size = 44}) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Center(
        child: icon == Icons.recent_actors_outlined
            ? IdPlaceholderIcon(color: accent, size: size * .52)
            : Icon(icon, color: accent, size: size * .52),
      ),
    );
  }

  Widget _picture(GovernmentIdDetails record, double size) => CatalogImage(
    url: record.imageUrl,
    size: size,
    fallback: _iconTile(_icon(record), size: size),
  );

  Widget _card({required Widget child, required VoidCallback onTap}) =>
      RoadmapCard(
        elevation: 1,
        child: MotionInkWell(onTap: onTap, child: child),
      );

  Widget _chevron() => Padding(
    padding: const EdgeInsets.only(left: 6),
    child: Icon(
      Icons.chevron_right_rounded,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );

  /// Who issues it and what the guide offers, on one quiet line. The type is
  /// left out when the list only holds one type.
  String _meta(GovernmentIdDetails record) {
    final type = record.recordType == 'document' ? 'Document' : 'Government ID';
    final oneType = _filter == 'IDs' || _filter == 'Documents';
    return [
      if (!oneType || record.issuedBy == null) type,
      ?record.issuedBy,
      if (record.isInformational) 'Information only',
    ].join(' • ');
  }

  Widget _row(GovernmentIdDetails record, {bool suggestion = false}) {
    final colors = Theme.of(context).colorScheme;
    final readiness = suggestion ? _readiness(record) : null;
    final status = readiness?.status;
    final ready = readiness?.ready == true;
    final dark = colors.brightness == Brightness.dark;
    final badgeBackground = ready
        ? AppTheme.completedGreen.withValues(alpha: .1)
        : (dark ? const Color(0xFF3B3220) : const Color(0xFFFFFAF0));
    final badgeForeground = ready
        ? (colors.brightness == Brightness.dark
              ? const Color(0xFF81C784)
              : AppTheme.completedGreen)
        : (dark ? const Color(0xFFFFD992) : const Color(0xFF805B12));
    final description = record.description;
    final secondary = TextStyle(
      fontSize: 13,
      height: 1.35,
      color: colors.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _card(
        onTap: () => _open(record),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _picture(record, 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (status != null) ...[
                      Text(readiness!.message, style: secondary),
                      const SizedBox(height: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBackground,
                          borderRadius: BorderRadius.circular(8),
                          border: ready
                              ? null
                              : Border.all(
                                  color: dark
                                      ? const Color(0xFF806B3D)
                                      : const Color(0xFFE5D3AA),
                                ),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: badgeForeground,
                          ),
                        ),
                      ),
                    ] else ...[
                      if (description != null) ...[
                        Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: secondary,
                        ),
                        const SizedBox(height: 5),
                      ],
                      Text(
                        _meta(record),
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              _chevron(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _searchField(ColorScheme colors) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color),
    );
    return TextField(
      controller: _search,
      textInputAction: TextInputAction.search,
      onChanged: (_) => setState(() {}),
      style: const TextStyle(fontSize: 15),
      decoration: InputDecoration(
        hintText: 'Search IDs, documents, or agencies',
        hintStyle: const TextStyle(fontSize: 14),
        filled: true,
        fillColor: _fill,
        isDense: true,
        prefixIcon: Icon(Icons.search_rounded, color: colors.primary),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: () => setState(_search.clear),
                icon: const Icon(Icons.cancel_rounded, size: 20),
              ),
        contentPadding: const EdgeInsets.symmetric(vertical: 13),
        enabledBorder: border(_border),
        focusedBorder: border(colors.primary),
        border: border(_border),
      ),
    );
  }

  Widget _filters(
    List<String> categories,
    ColorScheme colors, {
    required bool showTypes,
  }) => SingleChildScrollView(
    key: const ValueKey('directory-category-scroll'),
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final entry in <(String, bool)>[
          if (showTypes) ...[
            ('All', false),
            ('IDs', false),
            ('Documents', false),
          ],
          ...categories.map((category) => (category, true)),
        ])
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Builder(
              builder: (context) {
                final (label, category) = entry;
                final selected = category
                    ? _category == label
                    : _category == null && _filter == label;
                return ChoiceChip(
                  label: Text(label),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: colors.primary,
                  backgroundColor: _fill,
                  labelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? colors.onPrimary
                        : colors.onSurfaceVariant,
                  ),
                  side: BorderSide(color: selected ? colors.primary : _border),
                  shape: const StadiumBorder(),
                  onSelected: (_) {
                    if (!category) _refreshInventory();
                    setState(() {
                      if (category) {
                        _category = label;
                      } else {
                        _filter = label;
                        _category = null;
                      }
                    });
                  },
                );
              },
            ),
          ),
      ],
    ),
  );

  /// A loading failure or empty list that says what to do next.
  Widget _message({
    required IconData icon,
    required String title,
    required String body,
    String? action,
    VoidCallback? onAction,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 8),
      child: Column(
        children: [
          Icon(icon, size: 42, color: colors.onSurfaceVariant),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: colors.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(action)),
          ],
        ],
      ),
    );
  }

  void _retry() {
    _detailRequests.clear();
    final request = _load();
    setState(() {
      _catalog = request;
    });
    if (_inventory != null) unawaited(_loadCandidateDetails());
    _refreshInventory();
  }

  void _offlineCatalogUpdated() {
    if (mounted &&
        widget.loadIds == null &&
        ApiService.usingOfflineCatalog.value) {
      _retry();
    }
  }

  Widget _noResults(bool searching) {
    if (searching) {
      return _message(
        icon: Icons.search_off_rounded,
        title: 'No results found',
        body: 'Check the spelling, or try searching by agency.',
        action: 'Clear search',
        onAction: () => setState(_search.clear),
      );
    }
    return _message(
      icon: Icons.folder_off_outlined,
      title: 'Nothing here yet',
      body: 'Please check back soon.',
    );
  }

  String _resultsTitle() => switch (_filter) {
    'IDs' => 'Government IDs',
    'Documents' => 'Documents & Certifications',
    _ => _filter,
  };

  @override
  Widget build(BuildContext context) => DiroTourHost(
    tour: widget.diroTour,
    area: 'directory',
    child: _buildPage(context),
  );

  Widget _buildPage(
    BuildContext context,
  ) => FutureBuilder<List<GovernmentIdDetails>>(
    future: _catalog,
    builder: (context, snapshot) {
      if (snapshot.hasData) _lastCatalog = snapshot.data;
      final records = _lastCatalog ?? [];
      final query = _search.text.trim().toLowerCase();
      final categoryTitle = _categoryTitle;
      final categories =
          records
              .where(
                (record) =>
                    (!widget.documents || record.recordType == 'document') &&
                    (_filter != 'IDs' ||
                        record.recordType == 'government_id') &&
                    (_filter != 'Documents' || record.recordType == 'document'),
              )
              .map((record) => record.category?.trim())
              .whereType<String>()
              .where((category) => category.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
      final browsing =
          query.isNotEmpty ||
          _category != null ||
          _filter != 'All' ||
          widget.initialFilter != null ||
          widget.documents;
      final visible =
          records.where((record) {
            if (widget.documents && record.recordType != 'document') {
              return false;
            }
            if (_filter == 'IDs' && record.recordType != 'government_id') {
              return false;
            }
            if (_filter == 'Documents' && record.recordType != 'document') {
              return false;
            }
            if (_category != null && record.category?.trim() != _category) {
              return false;
            }
            return [
              record.name,
              record.issuedBy ?? '',
              record.description ?? '',
            ].any((text) => text.toLowerCase().contains(query));
          }).toList()..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
      final suggestions = rankedSuggestions(records, _readiness);
      if (widget.diroTour?.active == true) {
        bool example(GovernmentIdDetails r) =>
            r.recordType == 'government_id' &&
            r.guidanceMode == 'guided' &&
            r.name.toLowerCase().contains('passport');
        visible.sort(
          (a, b) => example(a) == example(b)
              ? a.name.compareTo(b.name)
              : example(a)
              ? -1
              : 1,
        );
      }
      final colors = Theme.of(context).colorScheme;
      final title = categoryTitle ?? 'Directory';
      final resultsTitle = query.isNotEmpty
          ? 'Search results'
          : categoryTitle != null
          ? null
          : _filter == 'All'
          ? 'All IDs and documents'
          : _resultsTitle();
      final resultCount =
          '${visible.length} ${visible.length == 1 ? 'result' : 'results'}';
      return ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.showBack) BackPageHeader(title),
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverFloatingHeader(
                      child: ColoredBox(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            AppTheme.pageGutter,
                            widget.showBack ? 10 : AppTheme.pageTop,
                            AppTheme.pageGutter,
                            8,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!widget.showBack) ...[
                                PageHeader(title),
                                const SizedBox(height: AppTheme.sectionGap),
                              ],
                              _searchField(colors),
                              if (categoryTitle == null ||
                                  categories.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _filters(
                                  categories,
                                  colors,
                                  showTypes: categoryTitle == null,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.pageGutter,
                        0,
                        AppTheme.pageGutter,
                        24,
                      ),
                      sliver: SliverList.list(
                        children: [
                          if (_lastCatalog == null &&
                              snapshot.connectionState !=
                                  ConnectionState.done) ...[
                            if (resultsTitle != null) _heading(resultsTitle),
                            const PageSkeleton(
                              label: 'Loading directory',
                              layout: SkeletonLayout.results,
                              showSectionHeadings: false,
                              scrollable: false,
                              padding: EdgeInsets.only(top: 14),
                            ),
                          ] else if (snapshot.hasError &&
                              _lastCatalog == null) ...[
                            _message(
                              icon: Icons.cloud_off_rounded,
                              title: 'Could not load the ID directory.',
                              body: 'Check your internet connection and try again.',
                              action: 'Retry',
                              onAction: _retry,
                            ),
                          ] else ...[
                            if (!browsing &&
                                suggestions.isNotEmpty &&
                                widget.diroTour?.active != true) ...[
                              _heading(
                                'Recommended for you',
                                'Based on the IDs and documents saved in My IDs & Docs.',
                              ),
                              for (final record in suggestions.take(3))
                                _row(record, suggestion: true),
                            ],
                            if (visible.isEmpty)
                              _noResults(query.isNotEmpty)
                            else ...[
                              _heading(resultsTitle, resultCount),
                              for (final record in visible)
                                DiroTarget(
                                  tour:
                                      record.recordType == 'government_id' &&
                                          record.guidanceMode == 'guided' &&
                                          record.name.toLowerCase().contains(
                                            'passport',
                                          )
                                      ? widget.diroTour
                                      : null,
                                  id: 'directoryPassport',
                                  child: _row(record),
                                ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
