import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/route_map.dart';
import 'place_search_screen.dart';

/// Live trip: searching, driver on the way, arrived, on trip, then rating.
class TripScreen extends StatefulWidget {
  const TripScreen({super.key, required this.initial});
  final Trip initial;

  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  late Trip _trip = widget.initial;
  LatLng? _driver;
  double _heading = 0;
  final _subs = <StreamSubscription>[];
  Timer? _poll;
  bool _ratingShown = false;

  Session get _session => context.read<Session>();

  @override
  void initState() {
    super.initState();
    final rt = context.read<Session>().realtime;
    _subs.add(rt.tripUpdates.listen((t) {
      if (t['id'] == _trip.id) _apply(Trip.fromJson(t));
    }));
    _subs.add(rt.driverLocations.listen((d) {
      if (d['tripId'] == _trip.id && mounted) {
        setState(() {
          _driver = LatLng((d['lat'] as num).toDouble(), (d['lng'] as num).toDouble());
          _heading = (d['heading'] as num?)?.toDouble() ?? 0;
        });
      }
    }));
    // Fallback in case a socket event is missed while the phone changes network.
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _refresh());
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final res = await _session.api.get('/trips/${_trip.id}');
      _apply(Trip.fromJson(Map<String, dynamic>.from(res)));
    } catch (_) {}
  }

  void _apply(Trip t) {
    if (!mounted) return;
    setState(() => _trip = t);
    if (t.status == 'COMPLETED' && !_ratingShown) {
      _ratingShown = true;
      _poll?.cancel();
      _showRating();
    }
  }

  Future<void> _cancel() async {
    final sure = await confirm(context, 'Cancel trip?',
        _trip.status == 'DRIVER_ARRIVED' ? 'Your driver is already waiting for you.' : 'You can book again at any time.',
        yes: 'Cancel trip', no: 'Keep trip');
    if (!sure || !mounted) return;
    try {
      await _session.api.post('/trips/${_trip.id}/cancel', {'reason': 'Passenger cancelled'});
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _share() async {
    try {
      final res = await _session.api.post('/trips/${_trip.id}/share');
      await Share.share('Follow my Apex Ride trip live: ${res['url']}');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _call() async {
    try {
      final res = await _session.api.post('/trips/${_trip.id}/call');
      final number = res['proxyNumber'] as String?;
      if (number == null) {
        if (mounted) showInfo(context, 'Calling is not set up yet on this server');
        return;
      }
      await launchUrl(Uri.parse('tel:$number'));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _addStop() async {
    final stop = await Navigator.push<Place>(context, MaterialPageRoute(builder: (_) => const PlaceSearchScreen(title: 'Add a stop')));
    if (stop == null || !mounted) return;
    try {
      final res = await _session.api.post('/trips/${_trip.id}/route', {
        'stops': [..._trip.stops.map((s) => s.toJson()), stop.toJson()],
      });
      final t = Trip.fromJson(Map<String, dynamic>.from(res));
      _apply(t);
      if (mounted) showInfo(context, 'Stop added. New fare ${cedis(t.fare)}');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _safety() {
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Safety', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            ListTile(leading: const Icon(Icons.ios_share), title: const Text('Share trip with a friend'), onTap: () {
              Navigator.pop(c);
              _share();
            }),
            ListTile(
              leading: const Icon(Icons.local_police_outlined),
              title: const Text('Call police (191)'),
              onTap: () => launchUrl(Uri.parse('tel:191')),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
              icon: const Icon(Icons.sos),
              label: const Text('Alert Apex safety team'),
              onPressed: () async {
                Navigator.pop(c);
                try {
                  final res = await _session.api.post('/trips/${_trip.id}/sos', {
                    if (_driver != null) 'lat': _driver!.latitude,
                    if (_driver != null) 'lng': _driver!.longitude,
                  });
                  if (mounted) showInfo(context, res['message'] as String);
                } catch (e) {
                  if (mounted) showError(context, e);
                }
              },
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _showRating() async {
    var stars = 5;
    final comment = TextEditingController();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(c).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('You have arrived', style: TextStyle(color: Colors.grey.shade600)),
            const SizedBox(height: 4),
            Text(cedis(_trip.fare), style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800)),
            Text(_trip.paymentMethod == 'CASH' ? 'Pay your driver in cash' : 'Paid with ${_trip.paymentMethod == 'MOMO' ? 'Mobile Money' : 'Apex Wallet'}'),
            const SizedBox(height: 20),
            Text('How was your trip with ${_trip.driver?.name ?? 'your driver'}?', style: const TextStyle(fontWeight: FontWeight.w600)),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  iconSize: 40,
                  onPressed: () => setSheet(() => stars = i),
                  icon: Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded, color: Brand.accent),
                ),
            ]),
            TextField(controller: comment, decoration: const InputDecoration(hintText: 'Add a comment (optional)')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await _session.api.post('/trips/${_trip.id}/rate', {
                    'stars': stars,
                    if (comment.text.trim().isNotEmpty) 'comment': comment.text.trim(),
                  });
                } catch (_) {}
                if (c.mounted) Navigator.pop(c);
              },
              child: const Text('Done'),
            ),
          ]),
        ),
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = _trip;
    return PopScope(
      canPop: !t.isActive,
      child: Scaffold(
        body: Stack(children: [
          Positioned.fill(
            child: RouteMap(
              pickup: t.pickup,
              dropoff: t.dropoff,
              stops: t.stops,
              polyline: t.polyline,
              driver: _driver,
              driverHeading: _heading,
              bottomPadding: 320,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                if (!t.isActive)
                  IconButton.filledTonal(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back)),
                const Spacer(),
                if (t.isActive && t.status != 'SEARCHING')
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: _safety,
                    icon: const Icon(Icons.shield_outlined),
                    label: const Text('Safety'),
                  ),
              ]),
            ),
          ),
          Align(alignment: Alignment.bottomCenter, child: _panel(t)),
        ]),
      ),
    );
  }

  Widget _panel(Trip t) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [BoxShadow(blurRadius: 16, color: Colors.black26)],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHandle(),
            ...switch (t.status) {
              'SEARCHING' => _searching(),
              'DRIVER_ASSIGNED' || 'DRIVER_ARRIVED' || 'IN_PROGRESS' => _withDriver(t),
              'NO_DRIVERS' => _ended('No drivers available', 'All drivers nearby are busy. Please try again in a few minutes.'),
              'CANCELLED' => _ended('Trip cancelled', t.driver == null ? 'Your request was cancelled.' : 'This trip was cancelled.'),
              _ => _ended('Trip completed', 'Thanks for riding with Apex.'),
            },
          ]),
        ),
      ),
    );
  }

  List<Widget> _searching() => [
        const SizedBox(height: 8),
        const LinearProgressIndicator(color: Brand.accent),
        const SizedBox(height: 16),
        const Text('Finding your driver…', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Matching you with the nearest available driver', style: TextStyle(color: Colors.grey.shade600)),
        const SizedBox(height: 16),
        _routeSummary(_trip),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: _cancel, child: const Text('Cancel request')),
      ];

  List<Widget> _withDriver(Trip t) {
    final d = t.driver;
    final eta = t.startedAt != null ? t.startedAt!.add(Duration(seconds: t.durationS)) : null;
    final headline = switch (t.status) {
      'DRIVER_ASSIGNED' => 'Your driver is on the way',
      'DRIVER_ARRIVED' => 'Your driver has arrived',
      _ => eta == null ? 'On your way' : 'Drop-off at ${DateFormat('HH:mm').format(eta)}',
    };
    return [
      Text(headline, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (d?.vehicle != null)
              Text('${d!.vehicle!.plate} • ${d.vehicle!.color} ${d.vehicle!.make} ${d.vehicle!.model}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text('${d?.name ?? ''}${d?.rating != null ? '  ★ ${d!.rating!.toStringAsFixed(2)}' : ''}',
                style: TextStyle(color: Colors.grey.shade600)),
          ]),
        ),
        Stack(children: [
          const CircleAvatar(radius: 28, child: Icon(Icons.person, size: 32)),
          if (d?.verified == true)
            const Positioned(right: 0, top: 0, child: Icon(Icons.verified, color: Brand.success, size: 20)),
        ]),
      ]),
      if (t.status != 'IN_PROGRESS' && t.pickupPin != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: surfaceMuted(context), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            const Icon(Icons.pin_outlined),
            const SizedBox(width: 10),
            const Expanded(child: Text('Give this PIN to your driver at pickup')),
            Text(t.pickupPin!, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 4)),
          ]),
        ),
      ],
      const SizedBox(height: 12),
      Row(children: [
        IconButton.filledTonal(onPressed: _call, icon: const Icon(Icons.call)),
        const SizedBox(width: 8),
        Expanded(child: FilledButton.tonalIcon(onPressed: _share, icon: const Icon(Icons.ios_share), label: const Text('Share ride'))),
      ]),
      const SizedBox(height: 8),
      _routeSummary(t),
      Row(children: [
        Text('${t.paymentMethod == 'CASH' ? 'Cash' : t.paymentMethod == 'MOMO' ? 'Mobile Money' : 'Apex Wallet'}  •  ${cedis(t.fare)}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        const Spacer(),
        if (t.stops.length < 2) TextButton.icon(onPressed: _addStop, icon: const Icon(Icons.add), label: const Text('Add stop')),
      ]),
      if (t.status != 'IN_PROGRESS') TextButton(onPressed: _cancel, child: const Text('Cancel trip')),
    ];
  }

  List<Widget> _ended(String title, String message) => [
        Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(message),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Back to home')),
      ];

  Widget _routeSummary(Trip t) => Column(children: [
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.trip_origin, color: Brand.success),
          title: Text(t.pickup.address, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        for (final s in t.stops)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.more_vert),
            title: Text(s.address, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.location_on),
          title: Text(t.dropoff.address, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ]);
}
