import '../../core/widgets/page_skeleton.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../core/api_config.dart';
import '../../core/widgets/catalog_image.dart';
import '../../models/government_id.dart';
import '../../services/api_service.dart';
import '../profile/manage_inventory_screen.dart';
import 'roadmap_widgets.dart';
import 'suggested_roadmap_screen.dart';
import 'id_journey.dart';
import 'journey_tutorial.dart';
import '../tutorial/diro_tour.dart';

class ConfirmDocumentsScreen extends StatefulWidget {
  const ConfirmDocumentsScreen({
    super.key,
    this.targetIds = const ['Passport ID'],
    this.targetCatalogIds = const [],
    this.targetDocumentIds = const [],
    this.existingJourneys = const [],
    this.loadCatalog,
    this.tutorial,
    this.diroTour,
  });
  final List<String> targetIds;
  final List<int> targetCatalogIds;
  final List<int> targetDocumentIds;
  final List<IdJourney> existingJourneys;
  final Future<List<GovernmentIdDetails>> Function(String type)? loadCatalog;
  final JourneyTutorial? tutorial;
  final DiroTour? diroTour;
  @override
  State<ConfirmDocumentsScreen> createState() => _ConfirmDocumentsScreenState();
}

class _ConfirmDocumentsScreenState extends State<ConfirmDocumentsScreen> {
  List<({String type, int id, String name, String? imageUrl})> _owned = [];
  bool _loading = true;
  bool _hasLoaded = false;
  String? _loadedSession;
  String? _error;
  int _generation = 0;

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final session = AuthService.instance.token;
    setState(() {
      _loading = true;
      _error = null;
      if (_loadedSession != session) {
        _owned = [];
        _hasLoaded = false;
      }
    });
    try {
      final data = await AuthService.instance.getInventory();
      final owned = <({String type, int id, String name, String? imageUrl})>[];
      final missingImageFields = <String>{};
      for (final type in ['government_id', 'document']) {
        final rows =
            data[type == 'government_id' ? 'government_ids' : 'documents'];
        if (rows is! List) throw const FormatException('Invalid My IDs & Docs');
        for (final row in rows) {
          if (row is! Map ||
              row['id'] is! int ||
              row['name'] is! String ||
              row['owned'] is! bool) {
            throw const FormatException('Invalid My IDs & Docs item');
          }
          if (row['owned'] == true) {
            if (row['image_url'] is! String ||
                (row['image_url'] as String).trim().isEmpty) {
              missingImageFields.add(type);
            }
            owned.add((
              type: type,
              id: row['id'] as int,
              name: row['name'] as String,
              imageUrl:
                  row['image_url'] is String &&
                      (row['image_url'] as String).trim().isNotEmpty
                  ? Uri.parse(ApiConfig.baseUrl)
                        .resolve((row['image_url'] as String).trim())
                        .toString()
                  : null,
            ));
          }
        }
      }
      if (mounted &&
          generation == _generation &&
          session == AuthService.instance.token) {
        setState(() {
          _owned = owned;
          _loadedSession = session;
          _hasLoaded = true;
          _loading = false;
        });
        if (missingImageFields.isNotEmpty) {
          unawaited(
            _loadCatalogImages(missingImageFields, generation, session),
          );
        }
      }
    } catch (error) {
      if (mounted &&
          generation == _generation &&
          session == AuthService.instance.token) {
        setState(() {
          _loading = false;
          _error = error is AuthException
              ? error.message
              : 'Unable to load saved IDs & Docs.';
        });
      }
    }
  }

  Future<void> _loadCatalogImages(
    Set<String> types,
    int generation,
    String? session,
  ) async {
    final images = <(String, int), String>{};
    await Future.wait(
      types.map((type) async {
        try {
          final records =
              await (widget.loadCatalog?.call(type) ??
                  (type == 'document'
                      ? ApiService.getDocuments()
                      : ApiService.getGovernmentIds()));
          for (final record in records) {
            final url = record.imageUrl;
            if (url != null) images[(type, record.id)] = url;
          }
        } catch (_) {
          // An unavailable catalog must not prevent residents reviewing Inventory.
        }
      }),
    );
    if (!mounted ||
        generation != _generation ||
        session != AuthService.instance.token ||
        images.isEmpty) {
      return;
    }
    setState(() {
      _owned = [
        for (final item in _owned)
          (
            type: item.type,
            id: item.id,
            name: item.name,
            imageUrl: item.imageUrl ?? images[(item.type, item.id)],
          ),
      ];
    });
  }

  void _continue() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => SuggestedRoadmapScreen(
        targetIds: widget.targetIds,
        targetCatalogIds: widget.targetCatalogIds,
        targetDocumentIds: widget.targetDocumentIds,
        ownedItems: _owned.map((item) => item.name).toList(),
        existingJourneys: widget.existingJourneys,
        tutorial: widget.tutorial,
        diroTour: widget.diroTour,
      ),
    ),
  );

  Widget _section(String title, String type) {
    final colors = Theme.of(context).colorScheme;
    final items = _owned.where((item) => item.type == type).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (_loading && !_hasLoaded)
          const PageSkeleton(
            label: 'Loading saved records',
            layout: SkeletonLayout.results,
            showSectionHeadings: false,
            scrollable: false,
            padding: EdgeInsets.zero,
          )
        else
          RoadmapCard(
            elevation: 1,
            child: items.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      'No saved items.',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final (index, item) in items.indexed) ...[
                        if (index > 0)
                          Divider(
                            height: 1,
                            color: colors.outlineVariant.withValues(alpha: .35),
                          ),
                        Padding(
                          key: ValueKey((item.type, item.id)),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              CatalogImage(
                                url: item.imageUrl,
                                size: 36,
                                radius: 10,
                                fallback: RoadmapRecordIcon(
                                  document: type == 'document',
                                  size: 36,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  item.name,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    height: 1.3,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => DiroTourHost(
    tour: widget.diroTour,
    area: 'documents',
    onSkip: () => Navigator.of(context).popUntil((route) => route.isFirst),
    child: _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.tutorial?.active == true)
              JourneyTutorialBanner(
                tutorial: widget.tutorial!,
                message: 'Review the IDs and documents you have. They help shape your journey. Edit them if needed, then tap Continue.',
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const RoadmapStepHeader(
                      step: 'STEP 2 OF 3',
                      title: 'Confirm your current documents',
                      subtitle: 'Review your saved IDs and documents before we build your ID journey.',
                    ),
                    const SizedBox(height: 16),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Your ID journey will cover: '),
                          TextSpan(
                            text: widget.targetIds.join(', '),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: colors.onSurface,
                            ),
                          ),
                        ],
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (_error != null) ...[
                      Text(_error!, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Retry My IDs & Docs'),
                      ),
                    ],
                    if (_loading || _hasLoaded || _error == null) ...[
                      _section('Owned IDs', 'government_id'),
                      const SizedBox(height: 16),
                      _section('Owned Documents', 'document'),
                      const SizedBox(height: 16),
                    ],
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ManageInventoryScreen(),
                          ),
                        );
                        if (mounted) await _load();
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Manage My IDs & Docs'),
                    ),
                  ],
                ),
              ),
            ),
            RoadmapBottomBar(
              action: DiroTarget(
                tour: widget.diroTour,
                id: 'documentsContinue',
                child: ElevatedButton(
                  onPressed: _loading || _error != null
                      ? null
                      : () {
                          widget.diroTour?.advance('documentsContinue');
                          _continue();
                        },
                  style: roadmapPrimaryButtonStyle(context),
                  child: const Text('Continue'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
