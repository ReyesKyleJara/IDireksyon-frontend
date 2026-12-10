import '../../core/widgets/page_skeleton.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as google;
import 'package:latlong2/latlong.dart';

import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/app_motion.dart';
import '../ids/barangay_offices.dart';
import 'map_services.dart';
import 'models/office_model.dart';
import 'office_details_screen.dart';
import 'office_finder_widgets.dart';

/// Which offices the chips show.
enum OfficeFilter { all, nearby, openNow }

/// The Office Finder list: search, filters, and one card per office. Opening
/// an office goes to [OfficeDetailsScreen].
class OfficeFinderScreen extends StatefulWidget {
  const OfficeFinderScreen({
    super.key,
    this.initialOffice,
    this.services,
    this.mapBuilder,
    this.launchDirections,
    this.showRoadEstimates,
    this.now,
  });

  /// Opens straight to this office's details, for links from other pages.
  final OfficeModel? initialOffice;
  final OfficeMapServices? services;
  final Widget Function(google.GoogleMap)? mapBuilder;
  final Future<bool> Function(Uri)? launchDirections;

  /// Null follows the server's switch (`meta.travel_times` on `GET /offices`),
  /// because travel estimates make billable Routes API calls. Tests set it.
  final bool? showRoadEstimates;

  /// The clock, for tests.
  final DateTime Function()? now;
  @override
  State<OfficeFinderScreen> createState() => _OfficeFinderScreenState();
}

class _OfficeFinderScreenState extends State<OfficeFinderScreen> {
  /// How far "Nearby" reaches, in a straight line.
  static const nearbyMeters = 10000.0;
  final _search = TextEditingController();
  late final OfficeMapServices _services;
  List<OfficeModel> _allOffices = [];
  bool _loadingOffices = true;
  String? _officesError;
  LatLng? _position;
  OfficeFilter _filter = OfficeFilter.all;
  bool _mapView = false;
  String? _message;
  bool _locating = false;
  Timer? _clock;
  DateTime get _now => widget.now?.call() ?? DateTime.now();
  @override
  void initState() {
    super.initState();
    _services = widget.services ?? OfficeMapServices();
    AuthService.instance.addListener(_authChanged);
    if (widget.initialOffice == null) {
      _loadOffices();
      _quietLocate();
      // Keeps "Open Now" true while the list is open.
      _clock = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_authChanged);
    _clock?.cancel();
    _search.dispose();
    if (widget.services == null) _services.dispose();
    super.dispose();
  }

  /// A saved or changed barangay in Account Details updates the list.
  void _authChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadOffices() async {
    try {
      final offices = await _services.offices();
      if (!mounted) return;
      setState(() {
        _allOffices = offices;
        _loadingOffices = false;
        _officesError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingOffices = false;
        _officesError = error is StateError
            ? error.message.toString()
            : 'Could not load offices. Check your connection and try again.';
      });
    }
  }

  void _retryOffices() {
    setState(() {
      _loadingOffices = true;
      _officesError = null;
    });
    _loadOffices();
  }

  /// Uses the location only if permission was already given; never prompts.
  Future<void> _quietLocate() async {
    final point = await _services.locateIfAllowed();
    if (!mounted || point == null || _position != null) return;
    setState(() => _position = point);
  }

  Future<bool> _locate() async {
    if (_locating) return false;
    setState(() {
      _locating = true;
      _message = null;
    });
    try {
      final point = await _services.locate();
      if (!mounted) return false;
      setState(() => _position = point);
      return true;
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = error is StateError
              ? error.message.toString()
              : 'Could not find your location. Please try again.',
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _choose(OfficeFilter filter) async {
    FocusScope.of(context).unfocus();
    if (filter == OfficeFilter.nearby && _position == null) {
      if (!await _locate()) return;
    }
    if (mounted) setState(() => _filter = filter);
  }

  LatLng? _point(OfficeModel office) {
    final location = OfficeModel.usableLocation(
      office.latitude,
      office.longitude,
    );
    return location == null
        ? null
        : LatLng(location.latitude, location.longitude);
  }

  double? _metersTo(OfficeModel office) {
    final position = _position;
    final point = _point(office);
    if (position == null || point == null) return null;
    return const Distance().distance(position, point).toDouble();
  }

  bool _isOwnBarangay(OfficeModel office) {
    final resident = BarangayOffices.residentBarangayId(
      AuthService.instance.user,
    );
    return resident != null && office.barangayId == resident;
  }

  List<OfficeModel> get _offices {
    final query = _search.text.trim().toLowerCase();
    final now = _now;
    final offices = _allOffices.where((office) {
      final records = office.records.join(' ');
      final matches =
          '${office.name} ${office.agency} ${office.agencyName} ${office.address} $records'
              .toLowerCase()
              .contains(query);
      if (!matches) return false;
      return switch (_filter) {
        OfficeFilter.all => true,
        OfficeFilter.nearby =>
          (_metersTo(office) ?? double.infinity) <= nearbyMeters,
        OfficeFilter.openNow => office.openStateAt(now)?.open ?? false,
      };
    }).toList();
    if (_position != null) {
      offices.sort((a, b) {
        final first = _metersTo(a);
        final second = _metersTo(b);
        // Offices without coordinates cannot be ranked, so they come last.
        if (first == null || second == null) {
          if (first != null) return -1;
          if (second != null) return 1;
          return a.name.compareTo(b.name);
        }
        return first.compareTo(second);
      });
    }
    // The resident's own barangay hall comes first; everything else keeps the
    // order chosen above. Other barangays' halls are still listed.
    final own = offices.where(_isOwnBarangay).toList();
    if (own.isNotEmpty) {
      offices.removeWhere(_isOwnBarangay);
      offices.insertAll(0, own);
    }
    return offices;
  }

  Future<void> _open(OfficeModel office) async {
    FocusScope.of(context).unfocus();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OfficeDetailsScreen(
          office: office,
          services: _services,
          position: _position,
          officesLoaded: true,
          mapBuilder: widget.mapBuilder,
          launchDirections: widget.launchDirections,
          showRoadEstimates: widget.showRoadEstimates,
          now: widget.now,
          onPosition: (point) {
            if (mounted && _position == null) {
              setState(() => _position = point);
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final initial = widget.initialOffice;
    if (initial != null) {
      return OfficeDetailsScreen(
        office: initial,
        services: _services,
        mapBuilder: widget.mapBuilder,
        launchDirections: widget.launchDirections,
        showRoadEstimates: widget.showRoadEstimates,
        now: widget.now,
      );
    }
    final offices = _offices;
    return Scaffold(
      backgroundColor: _pageColor,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverFloatingHeader(
                  child: ColoredBox(
                    color: _pageColor,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: 16,
                        bottom: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _header(),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 16,
                              top: 10,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _searchField(),
                                const SizedBox(height: 10),
                                _filters(),
                                const SizedBox(height: 10),
                                _viewPicker(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  sliver: SliverList.list(
                    children: [
                      if (_message != null) _messageBanner(),
                      if (_position == null && !_loadingOffices)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _locating ? null : _locate,
                            icon: const Icon(Icons.my_location_rounded),
                            label: Text(
                              _locating
                                  ? 'Finding your location?'
                                  : 'Use my location to show distances',
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                      _summaryLine(offices.length),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    4,
                    16,
                    24 + MediaQuery.paddingOf(context).bottom,
                  ),
                  sliver: SliverList.list(
                    children:
                        _mapView &&
                            !_loadingOffices &&
                            _officesError == null &&
                            offices.isNotEmpty
                        ? _mapBody(offices)
                        : _listBody(offices),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _viewPicker() {
    final colors = Theme.of(context).colorScheme;
    final dark = OfficeLook.dark(context);
    return Container(
      decoration: BoxDecoration(
        color: dark ? colors.surfaceContainerHighest : const Color(0xFFE3ECF9),
        borderRadius: BorderRadius.circular(30),
        border: dark ? null : Border.all(color: const Color(0xFFCFDDF0)),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeInOutCubic,
              alignment: _mapView
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: .5,
                child: Container(
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    color: AppTheme.primaryBlue,
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final isMap in [false, true])
                Expanded(
                  child: Semantics(
                    selected: _mapView == isMap,
                    button: true,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(30),
                        onTap: () {
                          FocusScope.of(context).unfocus();
                          setState(() => _mapView = isMap);
                        },
                        child: SizedBox(
                          height: 34,
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 240),
                              style: TextStyle(
                                color: _mapView == isMap
                                    ? Colors.white
                                    : colors.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                              child: Text(isMap ? 'Map' : 'List'),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _mapBody(List<OfficeModel> offices) {
    final located = offices.where((office) => _point(office) != null).toList();
    if (located.isEmpty) {
      return [
        _statePanel(
          icon: Icons.location_off_outlined,
          title: 'No map locations available',
          body: 'These offices do not have a saved location yet. Switch to List to see their details.',
        ),
      ];
    }
    final map = google.GoogleMap(
      initialCameraPosition: const google.CameraPosition(
        target: google.LatLng(14.82, 120.96),
        zoom: 12,
      ),
      // The map sits inside a scroll view; it must claim gestures that start
      // on it so panning and pinch-to-zoom reach the native map.
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
      },
      zoomControlsEnabled: false,
      myLocationButtonEnabled: false,
      mapToolbarEnabled: false,
      markers: {
        for (final office in located)
          google.Marker(
            markerId: google.MarkerId(office.id),
            position: google.LatLng(
              _point(office)!.latitude,
              _point(office)!.longitude,
            ),
            infoWindow: google.InfoWindow(
              title: office.name,
              snippet: 'Tap for office details',
              onTap: () => _open(office),
            ),
          ),
      },
    );
    return [
      if (located.length != offices.length)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '${offices.length - located.length} ${offices.length - located.length == 1 ? 'office has' : 'offices have'} no saved map location. See List for all offices.',
          ),
        ),
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          key: const ValueKey('office-finder-map'),
          height: (MediaQuery.sizeOf(context).height * .55).clamp(300.0, 600.0),
          child: widget.mapBuilder?.call(map) ?? map,
        ),
      ),
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text('Tap a pin, then its name to see office details.'),
      ),
    ];
  }

  Color get _pageColor => OfficeLook.dark(context)
      ? OfficeLook.page(context)
      : const Color(0xFFF3F7FD);
  Widget _header() {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageBackButton(color: OfficeLook.ink(context)),
            const SizedBox(width: 2),
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: kToolbarHeight),
                alignment: AlignmentDirectional.centerStart,
                child: Semantics(
                  header: true,
                  child: Text(
                    'Office Finder',
                    style: TextStyle(
                      fontSize: 24,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: OfficeLook.ink(context),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 20, top: 2),
          child: Text(
            'Find government offices, view details, and get directions.',
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _searchField() {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: OfficeLook.card(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: OfficeLook.border(context)),
      ),
      child: TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        onChanged: (_) => setState(() => _message = null),
        onSubmitted: (_) => FocusScope.of(context).unfocus(),
        style: const TextStyle(fontSize: 15),
        decoration: InputDecoration(
          hintText: 'Search office or agency',
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 22,
            color: colors.onSurfaceVariant,
          ),
          suffixIcon: _search.text.isNotEmpty
              ? IconButton(
                  tooltip: 'Clear search',
                  onPressed: () => setState(_search.clear),
                  icon: const Icon(Icons.cancel_rounded, size: 18),
                )
              : null,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }

  Widget _filters() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: Row(
      children: [
        _chip(OfficeFilter.all, 'All', null),
        const SizedBox(width: 8),
        _chip(OfficeFilter.nearby, 'Nearby', null, busy: _locating),
        const SizedBox(width: 8),
        _chip(OfficeFilter.openNow, 'Open Now', null),
      ],
    ),
  );
  Widget _chip(
    OfficeFilter filter,
    String label,
    IconData? icon, {
    bool busy = false,
  }) {
    final selected = _filter == filter;
    final foreground = selected ? Colors.white : OfficeLook.ink(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? AppTheme.primaryBlue : OfficeLook.card(context),
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? Colors.transparent : OfficeLook.border(context),
          ),
        ),
        child: InkWell(
          key: ValueKey('office-filter-${filter.name}'),
          customBorder: const StadiumBorder(),
          onTap: busy ? null : () => _choose(filter),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy)
                  SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: foreground,
                    ),
                  )
                else if (icon != null)
                  Icon(icon, size: 18, color: foreground),
                if (busy || icon != null) const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _messageBanner() {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        decoration: OfficeLook.cardBox(context, radius: 14),
        child: Row(
          children: [
            const SizedBox(width: 14),
            Icon(Icons.info_outline_rounded, size: 18, color: colors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  _message!,
                  style: const TextStyle(fontSize: 13.5, height: 1.35),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Dismiss message',
              onPressed: () => setState(() => _message = null),
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryLine(int count) {
    if (_loadingOffices || _officesError != null) return const SizedBox();
    final parts = [
      '$count ${count == 1 ? 'office' : 'offices'}',
      if (_position != null) 'nearest first (your barangay prioritized)',
      if (_position != null && count > 0) 'straight-line distances',
    ];
    return Padding(
      padding: const EdgeInsets.only(left: 4, top: 4, bottom: 4),
      child: Text(
        parts.join(' · '),
        style: TextStyle(
          fontSize: 12.5,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  List<Widget> _listBody(List<OfficeModel> offices) {
    if (_loadingOffices) {
      return const [
        PageSkeleton(
          label: 'Loading offices',
          layout: SkeletonLayout.offices,
          scrollable: false,
          padding: EdgeInsets.zero,
        ),
      ];
    }
    if (_officesError != null) {
      return [
        _statePanel(
          icon: Icons.cloud_off_rounded,
          title: _officesError!,
          action: TextButton.icon(
            onPressed: _retryOffices,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ),
      ];
    }
    if (offices.isEmpty) {
      return [
        switch (_filter) {
          OfficeFilter.nearby => _statePanel(
            icon: Icons.location_searching_rounded,
            title: 'No offices nearby',
            body: 'No offices found within 10 km. Tap All to see every office.',
          ),
          OfficeFilter.openNow => _statePanel(
            icon: Icons.schedule_rounded,
            title: 'No offices open right now',
            body: 'Only offices with listed hours are shown. Tap All to see every office.',
          ),
          OfficeFilter.all => _statePanel(
            icon: Icons.travel_explore_rounded,
            title: 'No matching offices',
            body: 'Try another office name, agency, or address.',
          ),
        },
      ];
    }
    return [for (final office in offices) _officeCard(office)];
  }

  /// Empty and error states share one calm layout.
  Widget _statePanel({
    required IconData icon,
    required String title,
    String? body,
    Widget? action,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 28, 12, 8),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: OfficeLook.tint(context),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 24, color: OfficeLook.ink(context)),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
          ),
          if (body != null) ...[
            const SizedBox(height: 4),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          ?action,
        ],
      ),
    );
  }

  Widget _officeCard(OfficeModel office) {
    final meters = _metersTo(office);
    final state = office.openStateAt(_now);
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: OfficeLook.card(context),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: OfficeLook.border(context)),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: .035),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: MotionInkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => _open(office),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          office.name,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                            color: OfficeLook.ink(context),
                          ),
                        ),
                        if (_isOwnBarangay(office)) ...[
                          const SizedBox(height: 6),
                          YourBarangayTag(office: office),
                        ],
                        const SizedBox(height: 5),
                        Text(
                          office.address,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (state != null || meters != null) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (state != null) OfficeStatusPill(state: state),
                              if (meters != null)
                                Text(
                                  OfficeLook.distance(meters),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
