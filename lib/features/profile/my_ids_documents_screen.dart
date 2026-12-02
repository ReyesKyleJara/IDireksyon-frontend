import 'package:flutter/material.dart';

import '../../core/auth/auth_service.dart';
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<bool> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await AuthService.instance.getInventory();
      List<_OwnedItem> owned(String key) {
        final rows = data[key];
        if (rows is! List) throw const FormatException('Invalid inventory');
        return rows.whereType<Map>().where((item) => item['owned'] == true).map(
          (item) {
            final id = item['id'];
            final name = item['name'];
            if (id is! int || name is! String)
              throw const FormatException('Invalid inventory item');
            final acronym = item['acronym'];
            return _OwnedItem(
              id,
              GovernmentIdDetails.formatName(
                name,
                acronym is String ? acronym : null,
              ),
            );
          },
        ).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      }

      final ids = owned('government_ids');
      final documents = owned('documents');
      if (!mounted) return false;
      setState(() {
        _ids = ids;
        _documents = documents;
        _loading = false;
      });
      return true;
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = 'Unable to load your IDs and documents. Please try again.';
        });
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
        appBar: AppBar(
          title: const Text('My IDs & Documents'),
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).pop(_changed),
          ),
        ),
        body: _loading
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
                padding: const EdgeInsets.all(20),
                children: [
                  const Text('IDs and documents you marked as available.'),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _edit,
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(
                      _ownedKeys.isEmpty
                          ? 'Add IDs & Documents'
                          : 'Edit IDs & Documents',
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (_showJourneyNotice && widget.onOpenJourneys != null) ...[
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
                    const Text('You haven’t added any IDs or documents yet.')
                  else ...[
                    _section('IDs', _ids),
                    const SizedBox(height: 20),
                    _section('Documents', _documents),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _section(String title, List<_OwnedItem> items) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      if (items.isEmpty)
        const Text('None added yet.')
      else
        for (final item in items) Card(child: ListTile(title: Text(item.name))),
    ],
  );
}

class _OwnedItem {
  const _OwnedItem(this.id, this.name);
  final int id;
  final String name;
}
