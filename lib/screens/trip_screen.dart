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
import '../widgets/art.dart';
import '../widgets/call_sheet.dart';
import '../widgets/common.dart';
import '../widgets/pay_due_sheet.dart';
import '../widgets/route_map.dart';
import 'chat_screen.dart';
import 'place_search_screen.dart';

/// Live trip: searching, driver on the way, arrived, on trip, then rating.
/// The map fills the screen; a sheet leads with the one thing that matters now.
class TripScreen extends StatefulWidget {
  const TripScreen({super.key, required this.initial});
  final Trip initial;

  /// The trip on screen right now, so a notification tap does not open it twice.
  static String? openTripId;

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
  int _unread = 0; // driver messages not yet seen
  final _map = GlobalKey<RouteMapState>();
  double _sheetExtent = 0.45;

  Session get _session => context.read<Session>();

  @override
  void initState() {
    super.initState();
    TripScreen.openTripId = _trip.id;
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
    _subs.add(rt.chatMessages.listen((m) {
      if (m['tripId'] == _trip.id && m['mine'] != true && ChatScreen.openTripId != _trip.id && mounted) {
        setState(() => _unread++);
      }
    }));
    _loadUnread();
    // Fallback in case a socket event is missed while the phone changes network.
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _refresh());
  }

  @override
  void dispose() {
    if (TripScreen.openTripId == _trip.id) TripScreen.openTripId = null;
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
      _finish(t);
    }
  }

  Future<void> _cancel() async {
    // Ask the server for the current fee: it depends on how long the driver has been on the way.
    var fee = _trip.cancelFeeNow;
    try {
      fee = ((await _session.api.get('/trips/${_trip.id}'))['cancelFeeNow'] as num?)?.round() ?? fee;
    } catch (_) {}
    if (!mounted) return;
    final waiting = _trip.status == 'DRIVER_ARRIVED' ? 'Your driver is already waiting for you. ' : '';
    final sure = await confirm(
      context,
      _trip.status == 'SEARCHING' ? 'Cancel your request?' : 'Cancel this trip?',
      fee > 0
          ? '${waiting}A ${cedis(fee)} cancellation fee applies${waiting.isEmpty ? ', because your driver is already on the way' : ''}. It goes to the driver for their time.'
          : _trip.status == 'SEARCHING' || _trip.driver == null
              ? 'You can book again at any time.'
              : 'Cancelling now is free.',
      yes: fee > 0 ? 'Cancel and pay ${cedis(fee)}' : 'Cancel trip',
      no: 'Keep trip',
      danger: true,
    );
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

  Future<void> _loadUnread() async {
    if (_trip.driver == null) return;
    try {
      final list = await _session.api.get('/trips/${_trip.id}/messages') as List;
      final n = list.where((m) => m['mine'] != true && m['readAt'] == null).length;
      if (mounted) setState(() => _unread = n);
    } catch (_) {}
  }

  Future<void> _openChat() async {
    setState(() => _unread = 0);
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ChatScreen(tripId: _trip.id, driverName: _trip.driver?.name ?? 'Driver', isDelivery: _trip.isDelivery)),
    );
    if (mounted) setState(() => _unread = 0);
  }

  Future<void> _call() async {
    try {
      final res = await _session.api.post('/trips/${_trip.id}/call');
      if (!mounted) return;
      await showCallSheet(context,
          name: _trip.driver?.name ?? (_trip.isDelivery ? 'your courier' : 'your driver'),
          number: res['proxyNumber'] as String?,
          code: res['code'] as String?,
          onChat: _openChat);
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
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHandle(),
            const Text('Safety', style: AppText.headline),
            const SizedBox(height: 4),
            Text('Help is one tap away. Our team sees your live location.', style: TextStyle(color: textMuted(c), fontSize: 16)),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const IconTile(Icons.ios_share, size: 48),
              title: const Text('Share trip with a friend'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(c);
                _share();
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const IconTile(Icons.local_police_outlined, size: 48),
              title: const Text('Call police (191)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => launchUrl(Uri.parse('tel:191')),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Brand.danger),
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

  /// A MoMo trip is paid right after drop-off, then the passenger rates the driver.
  Future<void> _finish(Trip t) async {
    if (t.amountDue > 0) {
      final paid = await showPayDueSheet(context, amount: t.amountDue, tripId: t.id);
      if (!mounted) return;
      showInfo(context, paid ? 'Payment received. Thank you!' : 'You can pay from Home before your next trip.');
    }
    await _showRating();
  }

  Future<void> _showRating() async {
    var stars = 0;
    final comment = TextEditingController();
    final d = _trip.driver;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.of(c).viewInsets.bottom + 24),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SheetHandle(),
              Text(_trip.isDelivery ? 'Delivered' : "You've arrived", textAlign: TextAlign.center, style: TextStyle(color: textMuted(c), fontSize: 16)),
              const SizedBox(height: 4),
              Text(cedis(_trip.fare), textAlign: TextAlign.center, style: AppText.display.copyWith(fontSize: 44)),
              const SizedBox(height: 4),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                PaymentBadge(_trip.paymentMethod),
                const SizedBox(width: 10),
                Text(_trip.paymentMethod == 'CASH' ? 'Pay your ${_trip.isDelivery ? 'courier' : 'driver'} in cash' : 'Paid with ${paymentLabels[_trip.paymentMethod]}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
              ]),
              const SizedBox(height: 24),
              Center(child: _Avatar(name: d?.name ?? 'Driver', verified: d?.verified == true, radius: 34)),
              const SizedBox(height: 12),
              Text('How was your ${_trip.isDelivery ? 'delivery' : 'trip'} with ${d?.name ?? (_trip.isDelivery ? 'your courier' : 'your driver')}?',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    iconSize: 46,
                    tooltip: '$i star${i > 1 ? 's' : ''}',
                    onPressed: () => setSheet(() => stars = i),
                    icon: Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: i <= stars ? Brand.accent : textMuted(c)),
                  ),
              ]),
              const SizedBox(height: 8),
              TextField(controller: comment, decoration: const InputDecoration(hintText: 'Add a comment (optional)')),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: stars == 0
                    ? null
                    : () async {
                        try {
                          await _session.api.post('/trips/${_trip.id}/rate', {
                            'stars': stars,
                            if (comment.text.trim().isNotEmpty) 'comment': comment.text.trim(),
                          });
                        } catch (_) {}
                        if (c.mounted) Navigator.pop(c);
                      },
                child: const Text('Submit rating'),
              ),
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('Not now')),
            ]),
          ),
        ),
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  /// Rough minutes until the driver reaches pickup, from the straight-line distance.
  int? get _pickupMinutes {
    if (_driver == null) return null;
    final m = distanceM(_driver!, _trip.pickup.latLng);
    return (m * 1.3 / 6.5 / 60).ceil().clamp(1, 99); // road factor 1.3, about 23 km/h in town
  }

  DateTime? get _dropoffAt {
    final t = _trip;
    if (t.status != 'IN_PROGRESS' || t.startedAt == null) return null;
    final planned = t.startedAt!.add(Duration(seconds: t.durationS));
    // Never show a time in the past while still driving.
    return planned.isBefore(DateTime.now()) ? DateTime.now().add(const Duration(minutes: 1)) : planned;
  }

  @override
  Widget build(BuildContext context) {
    final t = _trip;
    final h = MediaQuery.sizeOf(context).height;
    final inProgress = t.status == 'IN_PROGRESS';
    final initial = (switch (t.status) {
              'SEARCHING' => 300.0,
              'DRIVER_ASSIGNED' || 'DRIVER_ARRIVED' => 420.0,
              'IN_PROGRESS' => 340.0,
              _ => 280.0,
            } /
            h)
        .clamp(0.28, 0.7);
    final mins = _pickupMinutes;
    final drop = _dropoffAt;

    return PopScope(
      canPop: !t.isActive,
      child: Scaffold(
        body: Stack(children: [
          Positioned.fill(
            child: RouteMap(
              key: _map,
              pickup: t.pickup,
              dropoff: t.dropoff,
              stops: t.stops,
              reachedStops: t.reachedStops,
              polyline: t.polyline,
              driver: _driver,
              driverHeading: _heading,
              showPickup: !inProgress,
              bottomPadding: h * _sheetExtent + 70, // the Safety row sits above the sheet
              topPadding: MediaQuery.paddingOf(context).top + 100, // room for the label above a pin
              pickupLabel: t.status == 'DRIVER_ASSIGNED' && mins != null ? ('Pickup', '$mins min') : null,
              dropoffLabel: drop != null ? ('Dropoff', DateFormat('HH:mm').format(drop)) : null,
            ),
          ),
          if (!t.isActive)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: CircleButton(icon: Icons.arrow_back, elevated: true, onPressed: () => Navigator.pop(context), tooltip: 'Back'),
              ),
            ),
          // Buttons that ride just above the sheet.
          Positioned(
            left: 16,
            right: 16,
            bottom: h * _sheetExtent + 12,
            child: Row(children: [
              if (t.isActive && t.status != 'SEARCHING')
                Material(
                  color: surfaceCard(context),
                  elevation: 4,
                  shadowColor: Colors.black38,
                  borderRadius: BorderRadius.circular(30),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(30),
                    onTap: _safety,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                      child: Row(children: [
                        Icon(Icons.shield_outlined),
                        SizedBox(width: 8),
                        Text('Safety', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                ),
              const Spacer(),
              CircleButton(icon: Icons.near_me_outlined, elevated: true, onPressed: () => _map.currentState?.fit(), tooltip: 'Show route'),
            ]),
          ),
          NotificationListener<DraggableScrollableNotification>(
            onNotification: (n) {
              setState(() => _sheetExtent = n.extent);
              return false;
            },
            child: DraggableScrollableSheet(
              key: ValueKey(t.status),
              initialChildSize: initial,
              minChildSize: initial,
              maxChildSize: 0.92,
              snap: true,
              builder: (context, scroll) => _sheetBody(t, scroll),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _sheetBody(Trip t, ScrollController scroll) {
    final sections = switch (t.status) {
      'SEARCHING' => [_searchingHeader(), _routeSection(t, editable: false), _cancelSection('Cancel request')],
      'DRIVER_ASSIGNED' || 'DRIVER_ARRIVED' || 'IN_PROGRESS' => [
          _driverHeader(t),
          if (t.delivery != null) _deliverySection(t.delivery!),
          _routeSection(t),
          _paymentSection(t),
          _moreSection(t),
        ],
      'NO_DRIVERS' => [
          _endedHeader('No drivers available', 'All drivers nearby are busy. Please try again in a few minutes.', ArtKind.car),
          _routeSection(t, editable: false),
        ],
      'CANCELLED' => [_endedHeader('Trip cancelled', _cancelMessage(t), ArtKind.car), _routeSection(t, editable: false)],
      _ => [t.isDelivery ? _endedHeader('Delivered', 'Your parcel was handed over to ${t.delivery?.recipientName ?? 'the recipient'}.', artForCategory(t.category)) : _endedHeader('Trip completed', 'Thanks for riding with Apex.', artForCategory(t.category)), _routeSection(t, editable: false), _paymentSection(t)],
    };
    return Container(
      decoration: BoxDecoration(
        color: surfaceSunken(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
        boxShadow: const [BoxShadow(blurRadius: 24, color: Colors.black26)],
      ),
      child: ListView(
        controller: scroll,
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16),
        children: sections,
      ),
    );
  }

  String _cancelMessage(Trip t) => switch (t.cancelledBy) {
        _ when t.cancelReason == 'no_show' =>
          'Your driver waited at the pickup but could not find you. A ${cedis(t.cancellationFee)} no-show fee applies.',
        'PASSENGER' when t.cancellationFee > 0 => 'You cancelled this trip. A ${cedis(t.cancellationFee)} cancellation fee applies.',
        'PASSENGER' => 'You cancelled this trip.',
        'ADMIN' => 'Apex support cancelled this trip. Contact us if you have questions.',
        _ => 'This trip was cancelled.',
      };

  /// The top card: white, joined to the sheet's rounded top.
  Widget _headerCard(List<Widget> children) => Container(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
        decoration: BoxDecoration(color: surfaceCard(context), borderRadius: BorderRadius.circular(Radii.sheet)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const SheetHandle(), ...children]),
      );

  Widget _searchingHeader() => _headerCard([
        const SizedBox(height: 4),
        const Text('Finding your driver', style: AppText.headline),
        const SizedBox(height: 6),
        Text('Matching you with the nearest available driver', style: TextStyle(fontSize: 16, color: textMuted(context))),
        const SizedBox(height: 18),
        ClipRRect(borderRadius: BorderRadius.circular(4), child: const LinearProgressIndicator(minHeight: 6)),
      ]);

  Widget _driverHeader(Trip t) {
    final d = t.driver;
    final v = d?.vehicle;
    final mins = _pickupMinutes;
    final drop = _dropoffAt;
    final who = t.isDelivery ? 'Your courier' : 'Your driver';
    final (label, big) = switch (t.status) {
      'DRIVER_ASSIGNED' => mins == null ? ('$who is', 'On the way') : ('Pickup in', '$mins min'),
      'DRIVER_ARRIVED' => ('$who has', 'Arrived'),
      _ when t.isDelivery => drop == null ? ('Your parcel is', 'On its way') : ('Delivery at', DateFormat('HH:mm').format(drop)),
      _ => drop == null ? ('You are', 'On your way') : ('Dropoff at', DateFormat('HH:mm').format(drop)),
    };
    return _headerCard([
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 18)),
            Text(big, style: AppText.display.copyWith(fontSize: 40)),
          ]),
        ),
        SizedBox(
          width: 150,
          height: 86,
          child: Stack(children: [
            Positioned(left: 0, top: 6, child: ServiceArt(artForCategory(t.category), width: 118)),
            Positioned(right: 0, bottom: 0, child: _Avatar(name: d?.name ?? 'Driver', verified: d?.verified == true)),
          ]),
        ),
      ]),
      const SizedBox(height: 14),
      if (v != null)
        Text.rich(
          TextSpan(children: [
            TextSpan(text: v.plate, style: const TextStyle(fontWeight: FontWeight.w800)),
            TextSpan(text: ' · ${v.color} · ${v.make} ${v.model}'),
          ]),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
      const SizedBox(height: 2),
      Row(children: [
        Text(d?.name ?? '', style: TextStyle(fontSize: 17, color: textMuted(context))),
        if (d?.rating != null) ...[
          const SizedBox(width: 10),
          const Icon(Icons.star_rounded, size: 18, color: Brand.accent),
          Text(' ${d!.rating!.toStringAsFixed(2)}', style: TextStyle(fontSize: 16, color: textMuted(context))),
        ],
      ]),
      if (t.status != 'IN_PROGRESS' && t.pickupPin != null) ...[
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          decoration: BoxDecoration(color: surfaceMuted(context), borderRadius: BorderRadius.circular(Radii.tile)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Your pickup PIN', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text(t.isDelivery ? 'Give it to your courier when they collect the parcel' : 'Tell it to your driver to start the trip',
                    style: TextStyle(fontSize: 14, color: textMuted(context))),
              ]),
            ),
            Text(t.pickupPin!, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 6)),
          ]),
        ),
      ],
      const SizedBox(height: 18),
      Row(children: [
        CircleButton(icon: Icons.call, onPressed: _call, size: 56, tooltip: t.isDelivery ? 'Call courier' : 'Call driver'),
        const SizedBox(width: 12),
        Badge(
          isLabelVisible: _unread > 0,
          label: Text('$_unread'),
          backgroundColor: Brand.accent,
          child: CircleButton(icon: Icons.chat_bubble_outline_rounded, onPressed: _openChat, size: 56, tooltip: 'Message ${t.isDelivery ? 'courier' : 'driver'}'),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 56,
            child: SoftButton(label: t.isDelivery ? 'Share tracking' : 'Share ride', icon: Icons.ios_share, onPressed: _share),
          ),
        ),
      ]),
    ]);
  }

  Widget _endedHeader(String title, String message, ArtKind art) => _headerCard([
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AppText.headline),
              const SizedBox(height: 6),
              Text(message, style: TextStyle(fontSize: 16, color: textMuted(context))),
            ]),
          ),
          const SizedBox(width: 12),
          Opacity(opacity: 0.6, child: ServiceArt(art, width: 96)),
        ]),
        const SizedBox(height: 20),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Back to home')),
      ]);

  Widget _deliverySection(DeliveryInfo d) {
    final muted = TextStyle(fontSize: 15, color: textMuted(context));
    return SectionCard(
      title: 'Delivering to',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(d.recipientName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        if (d.recipientPhone != null) Text(d.recipientPhone!, style: muted),
        if ((d.note ?? '').isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(d.note!, style: muted),
        ],
        if (d.dropoffPin != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            decoration: BoxDecoration(color: surfaceMuted(context), borderRadius: BorderRadius.circular(Radii.tile)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Drop-off code', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text('We text it to ${d.recipientName.split(' ').first} when the parcel is collected. The courier needs it to hand over the parcel.',
                      style: TextStyle(fontSize: 14, color: textMuted(context))),
                ]),
              ),
              const SizedBox(width: 12),
              Text(d.dropoffPin!, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 6)),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _routeSection(Trip t, {bool editable = true}) {
    final inProgress = t.status == 'IN_PROGRESS';
    final canAdd = editable && t.isActive && t.stops.length < 2;
    return SectionCard(
      title: 'Route',
      action: canAdd ? TextButton(onPressed: _addStop, child: const Text('Add stop')) : null,
      child: RouteSteps(
        stops: [t.pickup.address, ...t.stops.map((s) => s.address), t.dropoff.address],
        dimmed: {
          if (inProgress) 0,
          for (final i in t.reachedStops) i + 1,
        },
      ),
    );
  }

  Widget _paymentSection(Trip t) => SectionCard(
        title: 'Payment',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Category: ${_categoryName(t.category)}', style: TextStyle(fontSize: 16, color: textMuted(context))),
          const SizedBox(height: 14),
          Row(children: [
            PaymentBadge(t.paymentMethod),
            const SizedBox(width: 14),
            Expanded(child: Text(paymentLabels[t.paymentMethod] ?? t.paymentMethod, style: const TextStyle(fontSize: 18))),
            Text(cedis(t.fare), style: AppText.price),
          ]),
          if (t.discount > 0) ...[
            const SizedBox(height: 6),
            Text('Includes ${cedis(t.discount)} discount', style: const TextStyle(color: Brand.offer, fontWeight: FontWeight.w600)),
          ],
        ]),
      );

  Widget _moreSection(Trip t) => SectionCard(
        title: 'More',
        padding: const EdgeInsets.fromLTRB(24, 22, 16, 10),
        child: Column(children: [
          _moreRow(Icons.ios_share, 'Share ride details', _share),
          _moreRow(Icons.shield_outlined, 'Safety', _safety),
          if (t.status != 'IN_PROGRESS') _moreRow(Icons.close_rounded, 'Cancel trip', _cancel, danger: true),
        ]),
      );

  Widget _moreRow(IconData icon, String label, VoidCallback onTap, {bool danger = false}) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: danger ? Brand.danger : null),
        title: Text(label, style: TextStyle(fontSize: 18, color: danger ? Brand.danger : null)),
        trailing: Icon(Icons.chevron_right, color: textMuted(context)),
        onTap: onTap,
      );

  Widget _cancelSection(String label) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: OutlinedButton(onPressed: _cancel, child: Text(label)),
      );

  String _categoryName(String c) => switch (c) {
        'COMFORT' => 'Comfort',
        'MOTO_DELIVERY' => 'Send Motorbike',
        'CAR_DELIVERY' => 'Car Delivery',
        _ => 'Apex',
      };
}

/// Driver initials in a circle with a verified tick.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.verified, this.radius = 32});
  final String name;
  final bool verified;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initials = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();
    return SizedBox(
      width: radius * 2 + 6,
      height: radius * 2 + 6,
      child: Stack(children: [
        Container(
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: const Color(0xFF2F3A4C),
            shape: BoxShape.circle,
            border: Border.all(color: surfaceCard(context), width: 3),
          ),
          alignment: Alignment.center,
          child: Text(initials.isEmpty ? '?' : initials,
              style: TextStyle(color: Colors.white, fontSize: radius * 0.7, fontWeight: FontWeight.w700)),
        ),
        if (verified)
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              decoration: BoxDecoration(color: surfaceCard(context), shape: BoxShape.circle),
              padding: const EdgeInsets.all(1.5),
              child: Icon(Icons.verified, color: Brand.success, size: radius * 0.62, semanticLabel: 'Verified driver'),
            ),
          ),
      ]),
    );
  }
}
