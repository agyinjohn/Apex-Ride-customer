import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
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

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    try {
      final res = await context.read<Session>().api.get('/me/recent-destinations') as List;
      if (mounted) setState(() => _recent = res.map((r) => Place.fromJson(Map<String, dynamic>.from(r))).toList());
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
    _loadRecent();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _loadRecent,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 12),
            Text(
              context.watch<Session>().firstName.isEmpty ? "Let's go places." : 'Hi ${context.watch<Session>().firstName}, where to?',
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 20),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.95,
              children: [
                _ServiceTile(icon: Icons.directions_car_filled, title: 'Ride', subtitle: 'Go now', onTap: () => _book(BookingMode.ride)),
                _ServiceTile(icon: Icons.event_available, title: 'Schedule', subtitle: 'Book ahead', onTap: () => _book(BookingMode.schedule)),
                _ServiceTile(icon: Icons.inventory_2_outlined, title: 'Send', subtitle: 'Parcels', onTap: () => _book(BookingMode.send)),
              ],
            ),
            const SizedBox(height: 20),
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _book(BookingMode.ride),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                decoration: BoxDecoration(color: surfaceMuted(context), borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  const Icon(Icons.search, size: 28),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Where to?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
                  ActionChip(
                    avatar: const Icon(Icons.schedule, size: 18),
                    label: const Text('Later'),
                    onPressed: () => _book(BookingMode.schedule),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            for (final p in _recent)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const IconTile(Icons.history),
                title: Text(p.address.split(',').first, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(p.address.contains(',') ? p.address.split(',').skip(1).join(',').trim() : ''),
                onTap: () => _book(BookingMode.ride, dropoff: p),
              ),
          ],
        ),
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(color: surfaceMuted(context), borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 40, color: Brand.accent),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text(subtitle, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
          ]),
        ),
      );
}
