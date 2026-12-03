import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../core/api_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/catalog_image.dart';
import '../../core/widgets/page_header.dart';
import '../home/diro_poses.dart';
import '../home/home_art.dart';
import '../roadmap/roadmap_widgets.dart';
import '../../models/government_id.dart';
import 'manage_inventory_screen.dart';

class MyIdsDocumentsScreen extends StatefulWidget {
  const MyIdsDocumentsScreen({super.key, this.onOpenJourneys});

  final VoidCallback? onOpenJourneys;

  @override
  State<MyIdsDocumentsScreen> createState() => _MyIdsDocumentsScreenState();
}

class _MyIdsDocumentsScreenState extends State<MyIdsDocumentsScreen> {
  List<_OwnedItem> _ids = [];
  List<_OwnedItem> _documents = [];
  bool _loading = true;
  bool _changed = false;
  bool _showJourneyNotice = false;
  String? _error;
  late final AuthService _auth = AuthService.instance;
  late int _inventoryRevision;
  String? _session;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _inventoryRevision = _auth.inventoryRevision;
    _session = _auth.token;
    _auth.addListener(_inventoryChanged);
    _load();
  }

  void _inventoryChanged() {
    if (_session == _auth.token &&
        _inventoryRevision == _auth.inventoryRevision) {
      return;
    }
    _session = _auth.token;
    _inventoryRevision = _auth.inventoryRevision;
    _load();
  }

  @override
  void dispose() {
    _auth.removeListener(_inventoryChanged);
    _loadGeneration++;
    super.dispose();
  }

  Future<bool> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _auth.getInventory();
      List<_OwnedItem> owned(String key) {
        final rows = data[key];
        if (rows is! List) throw const FormatException('Invalid My IDs & Docs');
        return rows.whereType<Map>().where((item) => item['owned'] == true).map(
          (item) {
            final id = item['id'];
            final name = item['name'];
            if (id is! int || name is! String) {
              throw const FormatException('Invalid My IDs & Docs item');
            }
            final acronym = item['acronym'];
            return _OwnedItem(
              id,
              GovernmentIdDetails.formatName(
                name,
                acronym is String ? acronym : null,
              ),
              item['image_url'] is String &&
                      (item['image_url'] as String).trim().isNotEmpty
                  ? Uri.parse(ApiConfig.baseUrl)
                        .resolve((item['image_url'] as String).trim())
                        .toString()
                  : null,
            );
          },
        ).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      }

      final ids = owned('government_ids');
      final documents = owned('documents');
      if (!mounted || generation != _loadGeneration) return false;
      setState(() {
        _ids = ids;
        _documents = documents;
        _loading = false;
      });
      return true;
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loading = false;
          _error = 'Unable to load your IDs and documents. Please try again.';
        });
      }
      return false;
    }
  }

  Set<String> get _ownedKeys => {
    for (final item in _ids) 'id:${item.id}',
    for (final item in _documents) 'document:${item.id}',
  };

  Future<void> _edit() async {
    final before = _ownedKeys;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ManageInventoryScreen()),
    );
    if (saved != true || !mounted) return;
    _changed = true;
    final loaded = await _load();
    if (!mounted) return;
    if (loaded &&
        (_ownedKeys.difference(before).isNotEmpty ||
            before.difference(_ownedKeys).isNotEmpty)) {
      setState(() => _showJourneyNotice = true);
    }
    final message = loaded
        ? 'Changes saved: ${_ownedKeys.difference(before).length} added, ${before.difference(_ownedKeys).length} removed.'
        : 'Changes saved. Please retry loading your updated list.';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const BackPageHeader('My IDs & Docs'),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(_error!, textAlign: TextAlign.center),
                            ),
                            TextButton(
                              onPressed: _load,
                              child: const Text('Try again'),
                            ),
                          ],
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
                        children: [
                          _banner(),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _edit,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(54),
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .primary,
                              foregroundColor: Theme.of(context)
                                  .colorScheme
                                  .onPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                              elevation: 1,
                            ),
                            icon: Icon(
                              _ownedKeys.isEmpty
                                  ? Icons.add_rounded
                                  : Icons.edit_outlined,
                            ),
                            label: Text(
                              _ownedKeys.isEmpty
                                  ? 'Add IDs & Documents'
                                  : 'Edit IDs & Documents',
                            ),
                          ),
                          const SizedBox(height: 24),
                          if (_showJourneyNotice &&
                              widget.onOpenJourneys != null) ...[
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Your saved ID journeys may need review. Open a journey and use its options to refresh requirements with your updated IDs and documents.',
                                    ),
                                    const SizedBox(height: 8),
                                    TextButton(
                                      onPressed: () {
                                        Navigator.of(context).pop(_changed);
                                        widget.onOpenJourneys!();
                                      },
                                      child: const Text('Open ID Journey'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (_ownedKeys.isEmpty)
                            const Text(
                              'You haven’t added any IDs or documents yet.',
                            )
                          else ...[
                            _section('IDs', _ids, document: false),
                            const SizedBox(height: 20),
                            _section('Documents', _documents, document: true),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _banner() {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: homeBannerGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: CustomPaint(
        painter: const BannerArtPainter(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 12, 20),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showDiro =
                  constraints.maxWidth >= 250 &&
                  MediaQuery.textScalerOf(context).scale(1) <= 1.5;
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your essentials, organized',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _countChip(
                              Icons.badge_outlined,
                              '${_ids.length} IDs',
                            ),
                            _countChip(
                              Icons.description_outlined,
                              '${_documents.length} Documents',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (showDiro) const DiroPoses(size: 100),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _countChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .16),
        border: Border.all(color: Colors.white.withValues(alpha: .2)),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _section(
    String title,
    List<_OwnedItem> items, {
    required bool document,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              document ? Icons.description_outlined : Icons.badge_outlined,
              color: colors.primary,
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: colors.tertiaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${items.length}',
                style: TextStyle(
                  color: colors.onTertiaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: AppTheme.cardBorder(colors)),
          ),
          child: items.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('None added yet.'),
                )
              : Column(
                  children: [
                    for (final (index, item) in items.indexed) ...[
                      if (index > 0)
                        Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: AppTheme.cardBorder(colors),
                        ),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            CatalogImage(
                              url: item.imageUrl,
                              size: 44,
                              fallback: RoadmapRecordIcon(
                                document: document,
                                size: 44,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.name,
                                style: const TextStyle(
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
}

class _OwnedItem {
  const _OwnedItem(this.id, this.name, this.imageUrl);
  final int id;
  final String name;
  final String? imageUrl;
}
