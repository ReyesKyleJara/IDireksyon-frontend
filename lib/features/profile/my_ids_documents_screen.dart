import 'ids_docs_widgets.dart';

import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
import '../../core/api_config.dart';
import '../../core/theme/app_theme.dart';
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
              IdsDocsHeader(
                title: 'My IDs & Documents',
                subtitle: 'Manage the IDs and documents you can use for your applications.',
                onBack: () => Navigator.of(context).pop(_changed),
              ),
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
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                        children: [
                          _banner(),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _edit,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .primary,
                              foregroundColor: Theme.of(context)
                                  .colorScheme
                                  .onPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(26),
                              ),
                              textStyle: const TextStyle(
                                fontFamily: 'Google Sans',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                              elevation: 0,
                            ),
                            icon: Icon(
                              _ownedKeys.isEmpty
                                  ? Icons.add_rounded
                                  : Icons.edit_outlined,
                              color: Theme.of(context).colorScheme.onPrimary,
                            ),
                            label: Text(
                              _ownedKeys.isEmpty
                                  ? 'Add IDs & Documents'
                                  : 'Edit IDs & Documents',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: dark
              ? [const Color(0xFF203A58), const Color(0xFF2B557C)]
              : [const Color(0xFFE0EDFF), const Color(0xFFADD0FF)],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: LayoutBuilder(
        builder: (context, bounds) => Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your essentials,\nready for your journey',
                    style: TextStyle(
                      color: dark ? Colors.white : const Color(0xFF0D2851),
                      fontSize: 19,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.45,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _countChip(
                        Icons.badge_outlined,
                        '${_ids.length} ${_ids.length == 1 ? 'ID' : 'IDs'}',
                      ),
                      _countChip(
                        Icons.description_outlined,
                        '${_documents.length} ${_documents.length == 1 ? 'Document' : 'Documents'}',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (bounds.maxWidth >= 320 &&
                MediaQuery.textScalerOf(context).scale(1) < 1.4)
              const IdsDocsCollectionArt(),
          ],
        ),
      ),
    );
  }

  Widget _countChip(IconData icon, String label) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: colors.brightness == Brightness.dark
            ? colors.surfaceContainer
            : Colors.white.withValues(alpha: .8),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: colors.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: colors.primary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(
    String title,
    List<_OwnedItem> items, {
    required bool document,
    bool preview = true,
  }) {
    final colors = Theme.of(context).colorScheme;
    final visible = preview ? items.take(3).toList() : items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              document ? Icons.description_outlined : Icons.badge_outlined,
              color: colors.primary,
              size: 24,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$title (${items.length})',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (preview && items.isNotEmpty)
              TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  showDragHandle: true,
                  isScrollControlled: true,
                  builder: (context) => SafeArea(
                    child: SizedBox(
                      height: MediaQuery.sizeOf(context).height * .65,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        child: _section(
                          title,
                          items,
                          document: document,
                          preview: false,
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('View all'),
                    Icon(Icons.chevron_right, size: 18),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        IdsDocsSurface(
          child: items.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('None added yet.'),
                )
              : Column(
                  children: [
                    for (final (index, item) in visible.indexed) ...[
                      if (index > 0)
                        Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: AppTheme.cardBorder(colors),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        child: Row(
                          children: [
                            IdsDocsThumbnail(
                              url: item.imageUrl,
                              document: document,
                            ),
                            const SizedBox(width: 14),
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
                            const SizedBox(width: 10),
                            const Icon(
                              Icons.check_circle_rounded,
                              color: Color(0xFF2CA34B),
                              size: 22,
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
