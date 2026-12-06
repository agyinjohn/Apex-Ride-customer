import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/art.dart';
import '../widgets/common.dart';
import '../widgets/pay_due_sheet.dart';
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
  int _owes = 0; // unpaid MoMo fare or cancellation fee, in pesewas
  final _subs = <StreamSubscription>[];

  @override
  void initState() {
    super.initState();
    _load();
    final rt = context.read<Session>().realtime;
    _subs.add(rt.walletUpdates.listen((_) => _loadOwes()));
    _subs.add(rt.tripUpdates.listen((t) {
      if (t['status'] == 'COMPLETED' || t['status'] == 'CANCELLED') _loadOwes(); // MoMo fare or cancellation fee
    }));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _loadOwes() async {
    try {
      final w = await context.read<Session>().api.get('/wallet');
      if (mounted) setState(() => _owes = ((w['owes'] as num?) ?? 0).round());
    } catch (_) {}
  }

  Future<void> _payOwed() async {
    final paid = await showPayDueSheet(context, amount: _owes, title: 'Pay what you owe');
    if (paid && mounted) showInfo(context, 'Payment received. Thank you!');
    _loadOwes();
  }

  Future<void> _load() async {
    final api = context.read<Session>().api;
    _loadOwes();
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
      // A street name helps the driver more than "Current location"; skip it if the lookup is slow.
      var address = 'Current location';
      try {
        if (!mounted) return null;
        final res = await context.read<Session>().api
            .get('/places/reverse', query: {'lat': '${pos.latitude}', 'lng': '${pos.longitude}'})
            .timeout(const Duration(seconds: 3));
        final named = res['address'] as String?;
        if (named != null && !named.startsWith('Pinned location')) address = named;
      } catch (_) {}
      return Place(address, pos.latitude, pos.longitude);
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
            if (_owes > 0) ...[
              _OwedBanner(amount: _owes, onPay: _payOwed),
              const SizedBox(height: 16),
            ],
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

/// An unpaid MoMo trip: shown above "Where to?" because it blocks the next booking.
class _OwedBanner extends StatelessWidget {
  const _OwedBanner({required this.amount, required this.onPay});
  final int amount;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: Brand.accent.withValues(alpha: isDark(context) ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(Radii.tile),
      ),
      child: Row(children: [
        const PaymentBadge('MOMO'),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${cedis(amount)} to pay', style: AppText.title),
            Text('For a MoMo trip or a cancellation fee. Pay to book again.', style: TextStyle(color: textMuted(context))),
          ]),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 18)),
          onPressed: onPay,
          child: const Text('Pay'),
        ),
      ]),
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
