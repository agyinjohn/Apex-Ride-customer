import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/art.dart';
import '../widgets/common.dart';
import 'home_shell.dart';
import 'place_search_screen.dart';
import 'ride_options_screen.dart';

enum BookingMode { ride, schedule, send }

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  List<Place> _recent = [];
  List<({String label, Place place})> _saved = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<Session>().api;
    try {
      final res = await api.get('/me/recent-destinations') as List;
      if (mounted) setState(() => _recent = res.map((r) => Place.fromJson(Map<String, dynamic>.from(r))).take(5).toList());
    } catch (_) {}
    try {
      final res = await api.get('/me/places') as List;
      if (mounted) {
        setState(
            () => _saved = res.map((r) => (label: r['label'] as String, place: Place.fromJson(Map<String, dynamic>.from(r)))).toList());
      }
    } catch (_) {}
  }

  /// Uses the phone's GPS for pickup; falls back to asking the user.
  Future<Place?> _currentPickup() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      return Place('Current location', pos.latitude, pos.longitude);
    } catch (_) {
      return null;
    }
  }

  Future<void> _book(BookingMode mode, {Place? dropoff}) async {
    final nav = Navigator.of(context);
    dropoff ??= await nav.push<Place>(MaterialPageRoute(
      builder: (_) => PlaceSearchScreen(title: mode == BookingMode.send ? 'Deliver to' : 'Where to?'),
    ));
    if (dropoff == null || !mounted) return;
    var pickup = await _currentPickup();
    if (!mounted) return;
    pickup ??= await nav.push<Place>(MaterialPageRoute(builder: (_) => const PlaceSearchScreen(title: 'Pickup point')));
    if (pickup == null || !mounted) return;
    await nav.push(MaterialPageRoute(builder: (_) => RideOptionsScreen(pickup: pickup!, dropoff: dropoff!, mode: mode)));
    _load();
  }

  String get _greeting {
    final h = DateTime.now().hour;
    final part = h < 12
        ? 'Good morning'
        : h < 17
            ? 'Good afternoon'
            : 'Good evening';
    final name = context.watch<Session>().firstName;
    return name.isEmpty ? part : '$part, $name';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, navClearance),
          children: [
            Text(_greeting, style: TextStyle(fontSize: 16, color: textMuted(context))),
            const SizedBox(height: 4),
            const Text("Let's go places.", style: AppText.display),
            const SizedBox(height: 24),
            Row(children: [
              Expanded(
                child: _ServiceTile(
                  art: ArtKind.car,
                  title: 'Ride',
                  subtitle: "Let's get moving",
                  onTap: () => _book(BookingMode.ride),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ServiceTile(
                  art: ArtKind.calendar,
                  title: 'Schedule',
                  subtitle: 'Book ahead',
                  onTap: () => _book(BookingMode.schedule),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            _ServiceTile(
              art: ArtKind.moto,
              title: 'Send',
              subtitle: 'Parcels across town, by bike or car',
              wide: true,
              onTap: () => _book(BookingMode.send),
            ),
            const SizedBox(height: 20),
            _WhereTo(onTap: () => _book(BookingMode.ride), onLater: () => _book(BookingMode.schedule)),
            const SizedBox(height: 8),
            for (final s in _saved.take(2))
              _PlaceRow(
                icon: s.label == 'Home'
                    ? Icons.home_outlined
                    : s.label == 'Work'
                        ? Icons.work_outline
                        : Icons.bookmark_outline,
                title: s.label,
                subtitle: s.place.address,
                onTap: () => _book(BookingMode.ride, dropoff: s.place),
              ),
            for (final p in _recent)
              _PlaceRow(
                icon: Icons.schedule,
                title: splitAddress(p.address).$1,
                subtitle: splitAddress(p.address).$2,
                onTap: () => _book(BookingMode.ride, dropoff: p),
              ),
          ],
        ),
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.art, required this.title, required this.subtitle, required this.onTap, this.wide = false});
  final ArtKind art;
  final String title, subtitle;
  final VoidCallback onTap;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(subtitle, textAlign: wide ? TextAlign.start : TextAlign.center, style: TextStyle(fontSize: 14, color: textMuted(context))),
      ],
    );
    return Material(
      color: surfaceMuted(context),
      borderRadius: BorderRadius.circular(Radii.tile),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.tile),
        onTap: onTap,
        child: Padding(
          padding: wide ? const EdgeInsets.fromLTRB(8, 14, 20, 14) : const EdgeInsets.fromLTRB(12, 18, 12, 18),
          child: wide
              ? Row(children: [const SizedBox(width: 4), ServiceArt(art, width: 120), const SizedBox(width: 12), Expanded(child: text)])
              : Column(children: [ServiceArt(art, width: 128), const SizedBox(height: 10), text]),
        ),
      ),
    );
  }
}

class _WhereTo extends StatelessWidget {
  const _WhereTo({required this.onTap, required this.onLater});
  final VoidCallback onTap, onLater;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: surfaceMuted(context), borderRadius: BorderRadius.circular(Radii.tile)),
        // "Where to?" and "Later" are siblings so each keeps its own tap target and screen-reader action.
        child: Row(children: [
          Expanded(
            child: Semantics(
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(Radii.tile),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 8, 22),
                  child: Row(children: [
                    Icon(Icons.search_rounded, size: 30, color: inkOrWhite(context)),
                    const SizedBox(width: 14),
                    const Text('Where to?', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Semantics(
              button: true,
              label: 'Book for later',
              excludeSemantics: true,
              onTap: onLater,
              child: Material(
                color: surfaceCard(context),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onLater,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(children: [
                      Icon(Icons.edit_calendar_outlined, size: 20, color: inkOrWhite(context)),
                      const SizedBox(width: 8),
                      const Text('Later', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ]),
      );
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.tile),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            IconTile(icon, size: 54, color: inkOrWhite(context)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                if (subtitle.isNotEmpty)
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: textMuted(context))),
              ]),
            ),
          ]),
        ),
      );
}
