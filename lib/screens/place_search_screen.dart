import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/places.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// Address search: saved places first, then suggestions from the API (Google Places, or the
/// server's built-in list). Falls back to a short offline list without a connection.
class PlaceSearchScreen extends StatefulWidget {
  const PlaceSearchScreen({super.key, required this.title});
  final String title;

  @override
  State<PlaceSearchScreen> createState() => _PlaceSearchScreenState();
}

class _Suggestion {
  const _Suggestion(this.id, this.title, this.subtitle, this.distanceM);
  final String id, title, subtitle;
  final num? distanceM;
}

class _PlaceSearchScreenState extends State<PlaceSearchScreen> {
  final _query = TextEditingController();
  List<({String label, Place place})> _saved = [];
  List<_Suggestion> _results = [];
  bool _searching = false;
  bool _offline = false;
  String? _opening; // the suggestion being looked up
  String _lastQuery = '';
  Timer? _debounce;
  Position? _here;
  // One token per search, ended by the pick, so Google bills it as one session.
  final String _session = _newSession();

  static String _newSession() {
    final r = Random.secure();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  @override
  void initState() {
    super.initState();
    _loadSaved();
    _locate();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    try {
      final res = await context.read<Session>().api.get('/me/places') as List;
      if (!mounted) return;
      setState(() => _saved = res
          .map((r) => (label: r['label'] as String, place: Place.fromJson(Map<String, dynamic>.from(r))))
          .toList());
    } catch (_) {}
  }

  /// Rough position for ranking nearby results first; never asks for permission here.
  Future<void> _locate() async {
    try {
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) return;
      _here = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 5)),
      );
    } catch (_) {}
  }

  void _onChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _search);
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q == _lastQuery) return;
    _lastQuery = q;
    if (q.length < 2) {
      setState(() {
        _results = [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    try {
      final res = await context.read<Session>().api.get('/places/autocomplete', query: {
        'q': q,
        'session': _session,
        if (_here != null) 'lat': _here!.latitude.toString(),
        if (_here != null) 'lng': _here!.longitude.toString(),
      });
      if (!mounted || q != _query.text.trim()) return; // a newer search is on its way
      setState(() {
        _offline = false;
        _results = [
          for (final r in res['results'] as List)
            _Suggestion(r['id'] as String, r['title'] as String, (r['subtitle'] as String?) ?? '', r['distanceM'] as num?),
        ];
      });
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    } finally {
      if (mounted && q == _query.text.trim()) setState(() => _searching = false);
    }
  }

  Future<void> _pick(_Suggestion s) async {
    setState(() => _opening = s.id);
    try {
      final res = await context.read<Session>().api.get('/places/${Uri.encodeComponent(s.id)}', query: {'session': _session});
      if (mounted) Navigator.pop(context, Place.fromJson(Map<String, dynamic>.from(res)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  static String _distance(num m) => m < 1000 ? '${(m / 50).round() * 50} m' : '${(m / 1000).toStringAsFixed(m < 10000 ? 1 : 0)} km';

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final saved = _saved.where((s) => q.isEmpty || s.label.toLowerCase().contains(q) || s.place.address.toLowerCase().contains(q));
    // The offline list shows before anything is typed, and as the fallback when search cannot reach Apex.
    final showLocal = q.length < 2 || _offline;
    final popular = showLocal ? popularPlaces.where((p) => q.isEmpty || p.address.toLowerCase().contains(q)) : const <Place>[];
    final nothing = !showLocal && !_searching && _results.isEmpty && saved.isEmpty && q.length >= 2;

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _query,
            autofocus: true,
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) {
              _lastQuery = '';
              _search();
            },
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search a place or address',
              suffixIcon: _searching
                  ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
                  : q.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _query.clear();
                            _onChanged('');
                          })
                      : null,
            ),
          ),
        ),
        ListTile(
          leading: IconTile(Icons.map_outlined, color: inkOrWhite(context)),
          title: const Text('Choose on map', style: TextStyle(fontWeight: FontWeight.w600)),
          onTap: () async {
            final p = await Navigator.push<Place>(context, MaterialPageRoute(builder: (_) => const MapPickScreen()));
            if (p != null && context.mounted) Navigator.pop(context, p);
          },
        ),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider()),
        if (_offline && q.length >= 2)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text("Can't reach Apex, showing places saved on this phone. Or choose on the map.",
                style: TextStyle(color: textMuted(context))),
          ),
        Expanded(
          child: ListView(children: [
            for (final s in saved)
              ListTile(
                leading: IconTile(Icons.bookmark_outline, color: inkOrWhite(context)),
                title: Text(s.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(s.place.address),
                onTap: () => Navigator.pop(context, s.place),
              ),
            if (!showLocal)
              for (final r in _results)
                ListTile(
                  leading: IconTile(Icons.place_outlined, color: inkOrWhite(context)),
                  title: Text(r.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: r.subtitle.isEmpty ? null : Text(r.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: _opening == r.id
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : r.distanceM == null
                          ? null
                          : Text(_distance(r.distanceM!), style: TextStyle(color: textMuted(context))),
                  onTap: _opening == null ? () => _pick(r) : null,
                ),
            if (q.isEmpty && popular.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                child: Text('Popular in Accra', style: TextStyle(fontWeight: FontWeight.w700, color: textMuted(context))),
              ),
            for (final p in popular)
              ListTile(
                leading: IconTile(Icons.place_outlined, color: inkOrWhite(context)),
                title: Text(p.address.split(',').first, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(p.address.contains(',') ? p.address.split(',').skip(1).join(',').trim() : 'Accra'),
                onTap: () => Navigator.pop(context, p),
              ),
            if (nothing)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text('No places match "${_query.text.trim()}". Check the spelling, or choose the spot on the map.',
                    textAlign: TextAlign.center, style: TextStyle(color: textMuted(context), fontSize: 15)),
              ),
          ]),
        ),
      ]),
    );
  }
}

class MapPickScreen extends StatefulWidget {
  const MapPickScreen({super.key});

  @override
  State<MapPickScreen> createState() => _MapPickScreenState();
}

class _MapPickScreenState extends State<MapPickScreen> {
  LatLng _center = const LatLng(5.5600, -0.2050);
  String? _address;
  bool _naming = false;
  int _seq = 0;

  /// Once the map stops, asks the API what is at the pin.
  Future<void> _name() async {
    final at = _center;
    final seq = ++_seq;
    setState(() => _naming = true);
    try {
      final res = await context.read<Session>().api.get('/places/reverse', query: {'lat': '${at.latitude}', 'lng': '${at.longitude}'});
      if (mounted && seq == _seq) setState(() => _address = res['address'] as String?);
    } catch (_) {
      if (mounted && seq == _seq) setState(() => _address = null);
    } finally {
      if (mounted && seq == _seq) setState(() => _naming = false);
    }
  }

  GoogleMapController? _map;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _name());
    _startHere();
  }

  /// Starts the map where the passenger is, if location is already allowed.
  Future<void> _startHere() async {
    try {
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) return;
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 5)),
      );
      if (!mounted) return;
      _center = LatLng(pos.latitude, pos.longitude);
      await _map?.moveCamera(CameraUpdate.newLatLng(_center));
      _name();
    } catch (_) {}
  }

  String get _fallback => 'Pinned location (${_center.latitude.toStringAsFixed(4)}, ${_center.longitude.toStringAsFixed(4)})';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Move the map to the spot')),
      body: Stack(children: [
        GoogleMap(
          initialCameraPosition: CameraPosition(target: _center, zoom: 15),
          onCameraMove: (pos) {
            _center = pos.target;
            if (_address != null) setState(() => _address = null);
          },
          onCameraIdle: _name,
          onMapCreated: (c) => _map = c,
          zoomControlsEnabled: false,
        ),
        const Center(child: Padding(padding: EdgeInsets.only(bottom: 40), child: Icon(Icons.location_pin, size: 48, color: Brand.accent))),
        Positioned(
          left: 16,
          right: 16,
          bottom: 24,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [BoxShadow(blurRadius: 12, color: Color(0x22000000))],
              ),
              child: Row(children: [
                const Icon(Icons.place_outlined),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(_naming ? 'Finding the address…' : (_address ?? _fallback),
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () => Navigator.pop(context, Place(_address ?? _fallback, _center.latitude, _center.longitude)),
              child: const Text('Confirm location'),
            ),
          ]),
        ),
      ]),
    );
  }
}
