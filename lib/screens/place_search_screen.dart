import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/places.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// Search saved places and popular places, or drop a pin on the map.
/// Swap the local list for Google Places Autocomplete once you have a key.
class PlaceSearchScreen extends StatefulWidget {
  const PlaceSearchScreen({super.key, required this.title});
  final String title;

  @override
  State<PlaceSearchScreen> createState() => _PlaceSearchScreenState();
}

class _PlaceSearchScreenState extends State<PlaceSearchScreen> {
  final _query = TextEditingController();
  List<({String label, Place place})> _saved = [];

  @override
  void initState() {
    super.initState();
    _loadSaved();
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

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final saved = _saved.where((s) => q.isEmpty || s.label.toLowerCase().contains(q) || s.place.address.toLowerCase().contains(q));
    final popular = popularPlaces.where((p) => q.isEmpty || p.address.toLowerCase().contains(q));

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _query,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search a place in Accra'),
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
        Expanded(
          child: ListView(children: [
            for (final s in saved)
              ListTile(
                leading: IconTile(Icons.bookmark_outline, color: inkOrWhite(context)),
                title: Text(s.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(s.place.address),
                onTap: () => Navigator.pop(context, s.place),
              ),
            for (final p in popular)
              ListTile(
                leading: IconTile(Icons.place_outlined, color: inkOrWhite(context)),
                title: Text(p.address.split(',').first, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(p.address.contains(',') ? p.address.split(',').skip(1).join(',').trim() : 'Accra'),
                onTap: () => Navigator.pop(context, p),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Move the map to the spot')),
      body: Stack(children: [
        GoogleMap(
          initialCameraPosition: CameraPosition(target: _center, zoom: 15),
          onCameraMove: (pos) => _center = pos.target,
          zoomControlsEnabled: false,
        ),
        const Center(child: Padding(padding: EdgeInsets.only(bottom: 40), child: Icon(Icons.location_pin, size: 48, color: Brand.accent))),
        Positioned(
          left: 16,
          right: 16,
          bottom: 24,
          child: FilledButton(
            onPressed: () => Navigator.pop(
              context,
              Place('Pinned location (${_center.latitude.toStringAsFixed(4)}, ${_center.longitude.toStringAsFixed(4)})',
                  _center.latitude, _center.longitude),
            ),
            child: const Text('Confirm location'),
          ),
        ),
      ]),
    );
  }
}
