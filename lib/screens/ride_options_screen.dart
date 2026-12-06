import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/art.dart';
import '../widgets/common.dart';
import '../widgets/pay_due_sheet.dart';
import '../widgets/recipient_sheet.dart';
import '../widgets/route_map.dart';
import 'home_tab.dart';
import 'place_search_screen.dart';
import 'trip_screen.dart';

/// Upfront price per category, like "Apex GH₵39, was GH₵51", over the route map.
class RideOptionsScreen extends StatefulWidget {
  const RideOptionsScreen({super.key, required this.pickup, required this.dropoff, this.mode = BookingMode.ride});
  final Place pickup, dropoff;
  final BookingMode mode;

  @override
  State<RideOptionsScreen> createState() => _RideOptionsScreenState();
}

class _RideOptionsScreenState extends State<RideOptionsScreen> {
  QuoteResult? _quotes;
  String? _selected;
  String _payment = 'CASH';
  DateTime? _scheduledFor;
  String? _promoCode;
  Recipient? _recipient; // deliveries only
  final _stops = <Place>[];
  bool _loading = true;
  bool _requesting = false;
  final _sheetKey = GlobalKey();
  double _sheetHeight = 0;

  /// Measures the sheet after layout so the map can keep the route above it.
  void _measureSheet() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final h = (_sheetKey.currentContext?.findRenderObject() as RenderBox?)?.size.height ?? 0;
      if (mounted && (h - _sheetHeight).abs() > 8) setState(() => _sheetHeight = h);
    });
  }
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<Session>().api.post('/quotes', {
        'pickup': widget.pickup.toJson(),
        'dropoff': widget.dropoff.toJson(),
        if (_stops.isNotEmpty) 'stops': _stops.map((s) => s.toJson()).toList(),
        if (_promoCode != null) 'promoCode': _promoCode,
      });
      final q = QuoteResult.fromJson(Map<String, dynamic>.from(res));
      final visible = _visible(q);
      setState(() {
        _quotes = q;
        _selected = visible.any((o) => o.category == _selected) ? _selected : (visible.isEmpty ? null : visible.first.category);
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
      if (_promoCode != null) _promoCode = null;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<QuoteOption> _visible(QuoteResult q) => q.options.where((o) {
        if (widget.mode == BookingMode.send) return o.isDelivery;
        if (widget.mode == BookingMode.schedule) return !o.isDelivery;
        return true;
      }).toList();

  Future<void> _addStop() async {
    if (_stops.length >= 2) {
      showInfo(context, 'You can add up to 2 stops');
      return;
    }
    final stop = await Navigator.push<Place>(context, MaterialPageRoute(builder: (_) => const PlaceSearchScreen(title: 'Add a stop')));
    if (stop == null || !mounted) return;
    setState(() => _stops.add(stop));
    _load();
  }

  Future<void> _editRoute() async {
    final removed = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHandle(),
            const Text('Your route', style: AppText.headline),
            const SizedBox(height: 8),
            RouteSteps(
              stops: [widget.pickup.address, ..._stops.map((s) => s.address), widget.dropoff.address],
              trailing: {
                for (var i = 0; i < _stops.length; i++)
                  i + 1: IconButton(onPressed: () => Navigator.pop(c, i), icon: const Icon(Icons.close), tooltip: 'Remove stop'),
              },
            ),
            if (_stops.length < 2) ...[
              const SizedBox(height: 8),
              SoftButton(label: 'Add stop', icon: Icons.add, onPressed: () => Navigator.pop(c, -1)),
            ],
          ]),
        ),
      ),
    );
    if (removed == -1) return _addStop();
    if (removed != null) {
      setState(() => _stops.removeAt(removed));
      _load();
    }
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 30)), initialDate: now);
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 30))));
    if (time == null) return;
    final when = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (when.isBefore(now.add(const Duration(minutes: 20)))) {
      if (mounted) showInfo(context, 'Pick a time at least 20 minutes from now');
      return;
    }
    setState(() => _scheduledFor = when);
  }

  Future<void> _choosePayment() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHandle(),
            const Padding(padding: EdgeInsets.fromLTRB(12, 0, 12, 8), child: Text('Payment', style: AppText.headline)),
            for (final m in paymentLabels.keys)
              ListTile(
                leading: PaymentBadge(m),
                title: Text(paymentLabels[m]!),
                subtitle: switch (m) {
                  'CASH' => const Text('Pay the driver at drop-off'),
                  'MOMO' => const Text('Pay in the app right after drop-off'),
                  _ => const Text('Paid from your balance'),
                },
                trailing: m == _payment ? const Icon(Icons.check_circle, color: Brand.accent) : null,
                onTap: () => Navigator.pop(c, m),
              ),
            const Divider(),
            ListTile(
              leading: const SizedBox(width: 44, child: Icon(Icons.local_offer_outlined)),
              title: Text(_promoCode == null ? 'Add promo code' : 'Promo code: $_promoCode'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(c, 'PROMO'),
            ),
          ]),
        ),
      ),
    );
    if (choice == 'PROMO') {
      final code = await _askPromo();
      if (code != null && code.isNotEmpty) {
        _promoCode = code.toUpperCase();
        _load();
      }
    } else if (choice != null) {
      setState(() => _payment = choice);
    }
  }

  Future<String?> _askPromo() {
    final ctrl = TextEditingController();
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.of(c).viewInsets.bottom + 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SheetHandle(),
          const Text('Promo code', style: AppText.headline),
          const SizedBox(height: 16),
          TextField(
            controller: ctrl,
            textCapitalization: TextCapitalization.characters,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Enter code'),
            onSubmitted: (v) => Navigator.pop(c, v.trim()),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Apply')),
        ]),
      ),
    );
  }

  Future<void> _request() async {
    final q = _quotes;
    if (q == null || _selected == null) return;
    if (widget.mode == BookingMode.schedule && _scheduledFor == null) return _pickSchedule();
    if (DateTime.now().isAfter(q.expiresAt)) {
      showInfo(context, 'Prices updated');
      return _load();
    }
    final option = q.options.firstWhere((o) => o.category == _selected);
    if (option.isDelivery && _recipient == null) {
      final r = await showRecipientSheet(context);
      if (r == null || !mounted) return;
      setState(() => _recipient = r);
    }
    setState(() => _requesting = true);
    try {
      final res = await context.read<Session>().api.post('/trips', {
        'quoteId': option.quoteId,
        'paymentMethod': _payment,
        if (_scheduledFor != null) 'scheduledFor': _scheduledFor!.toUtc().toIso8601String(),
        if (option.isDelivery) 'delivery': _recipient!.toJson(),
      });
      final trip = Trip.fromJson(Map<String, dynamic>.from(res));
      if (!mounted) return;
      if (trip.status == 'SCHEDULED') {
        showInfo(context, 'Ride scheduled for ${DateFormat('EEE d MMM, HH:mm').format(_scheduledFor!)}');
        Navigator.pop(context);
      } else {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => TripScreen(initial: trip)));
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 402) return _payDueThenRetry();
      showError(context, e);
      if (e.message.contains('expired')) _load();
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  /// The passenger still owes for an earlier MoMo trip: pay it, then book.
  Future<void> _payDueThenRetry() async {
    setState(() => _requesting = false);
    try {
      final owes = ((await context.read<Session>().api.get('/wallet'))['owes'] as num?)?.round() ?? 0;
      if (!mounted || owes <= 0) return;
      final paid = await showPayDueSheet(context, amount: owes, title: 'Pay for your last trip');
      if (paid && mounted) await _request();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _quotes;
    final options = q == null ? <QuoteOption>[] : _visible(q);
    final selected = options.where((o) => o.category == _selected).firstOrNull;
    final eta = selected?.pickupEtaS;
    final start = _scheduledFor ?? DateTime.now().add(Duration(seconds: eta ?? 0));
    final media = MediaQuery.of(context);
    _measureSheet();
    final sheetMax = media.size.height * 0.5;

    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: RouteMap(
            pickup: widget.pickup,
            dropoff: widget.dropoff,
            stops: _stops,
            polyline: q?.polyline,
            bottomPadding: _sheetHeight > 0 ? _sheetHeight : sheetMax,
            topPadding: media.padding.top + 90,
            pickupLabel: _scheduledFor != null ? ('Pickup', DateFormat('HH:mm').format(_scheduledFor!)) : eta == null ? null : ('Pickup', minutes(eta)),
            dropoffLabel: q == null ? null : ('Dropoff', DateFormat('HH:mm').format(start.add(Duration(seconds: q.durationS)))),
          ),
        ),
        SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: _routeBar(q))),
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            key: _sheetKey,
            constraints: BoxConstraints(maxHeight: media.size.height * 0.58),
            child: _sheet(q, options, selected),
          ),
        ),
      ]),
    );
  }

  Widget _routeBar(QuoteResult? q) {
    final from = splitAddress(widget.pickup.address).$1, to = splitAddress(widget.dropoff.address).$1;
    return Material(
      color: surfaceCard(context),
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(Radii.card),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(children: [
          IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context), tooltip: 'Close'),
          Expanded(
            child: InkWell(
              onTap: _editRoute,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: from, style: const TextStyle(color: Brand.accent)),
                    TextSpan(text: _stops.isEmpty ? '  →  ' : '  →  ${_stops.length} stop${_stops.length > 1 ? 's' : ''}  →  '),
                    TextSpan(text: to),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
          IconButton(icon: const Icon(Icons.add), onPressed: _addStop, tooltip: 'Add stop'),
        ]),
      ),
    );
  }

  Widget _sheet(QuoteResult? q, List<QuoteOption> options, QuoteOption? selected) {
    final body = Container(
      decoration: BoxDecoration(
        color: surfaceCard(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
        boxShadow: const [BoxShadow(blurRadius: 24, color: Colors.black26)],
      ),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SheetHandle(),
          if (q != null && q.surge > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.trending_up, size: 18, color: Colors.orange.shade800),
                const SizedBox(width: 6),
                Text('High demand: prices are ${q.surge}x', style: TextStyle(color: Colors.orange.shade800, fontWeight: FontWeight.w600)),
              ]),
            ),
          Flexible(child: _buildOptions(options)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (selected?.isDelivery == true) _recipientRow(),
              Row(children: [
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _choosePayment,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                    child: Row(children: [
                      PaymentBadge(_payment),
                      const SizedBox(width: 14),
                      Text(paymentLabels[_payment]!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                      if (_promoCode != null) ...[
                        const SizedBox(width: 8),
                        Text('· $_promoCode', style: const TextStyle(fontSize: 16, color: Brand.offer, fontWeight: FontWeight.w600)),
                      ],
                      const SizedBox(width: 4),
                      const Icon(Icons.keyboard_arrow_down_rounded),
                    ]),
                  ),
                ),
                const Spacer(),
                if (_scheduledFor != null)
                  ActionChip(
                    avatar: const Icon(Icons.event, size: 18),
                    label: Text(DateFormat('EEE d MMM, HH:mm').format(_scheduledFor!)),
                    onPressed: _pickSchedule,
                  ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: FilledButton(
                    onPressed: selected == null || _requesting || _loading ? null : _request,
                    child: _requesting
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : Text(selected == null
                            ? 'Choose an option'
                            : selected.isDelivery && _recipient == null
                                ? 'Add recipient'
                            : widget.mode == BookingMode.schedule || _scheduledFor != null
                                ? (_scheduledFor == null ? 'Pick a time' : 'Schedule ${selected.name}')
                                : 'Select ${selected.name}'),
                  ),
                ),
                if (widget.mode != BookingMode.send) ...[
                  const SizedBox(width: 12),
                  Material(
                    color: Brand.accent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _pickSchedule,
                      child: const SizedBox(
                        width: 58,
                        height: 58,
                        child: Icon(Icons.edit_calendar_outlined, color: Colors.white, semanticLabel: 'Schedule for later'),
                      ),
                    ),
                  ),
                ],
              ]),
            ]),
          ),
        ]),
      ),
    );

    final promo = q?.promotionTitle;
    if (promo == null) return body;
    // The offer banner peeks out from behind the sheet's rounded top.
    return Stack(children: [
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: 90,
        child: Container(
          alignment: Alignment.topCenter,
          padding: const EdgeInsets.only(top: 14),
          decoration: const BoxDecoration(
            color: Brand.offer,
            borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.bolt, color: Colors.white),
            const SizedBox(width: 4),
            Text(promo, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17)),
          ]),
        ),
      ),
      Padding(padding: const EdgeInsets.only(top: 50), child: body),
    ]);
  }

  Widget _recipientRow() {
    final r = _recipient;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final next = await showRecipientSheet(context, initial: r);
        if (next != null && mounted) setState(() => _recipient = next);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: surfaceMuted(context), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.person_pin_circle_outlined),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: r == null
                ? const Text('Add who is receiving it', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500))
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('To ${r.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                    Text([r.phone, if (r.note.isNotEmpty) r.note].join(' · '),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: textMuted(context))),
                  ]),
          ),
          Icon(r == null ? Icons.add : Icons.edit_outlined, color: textMuted(context)),
        ]),
      ),
    );
  }

  Widget _buildOptions(List<QuoteOption> options) {
    if (_loading && _quotes == null) {
      return const Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 12),
          SoftButton(label: 'Try again', onPressed: _load),
        ]),
      );
    }
    final withEta = options.where((o) => o.pickupEtaS != null).toList();
    final fastest = withEta.length > 1 ? withEta.reduce((a, b) => a.pickupEtaS! <= b.pickupEtaS! ? a : b).category : null;
    return AnimatedOpacity(
      opacity: _loading ? 0.5 : 1,
      duration: const Duration(milliseconds: 150),
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
        for (final (i, o) in options.indexed)
          _OptionRow(
            option: o,
            selected: o.category == _selected,
            tags: [if (i == 0 && o.pickupEtaS != null) 'Recommended', if (o.category == fastest) 'Fastest'],
            onTap: () => setState(() => _selected = o.category),
          ),
      ]),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.option, required this.selected, required this.tags, required this.onTap});
  final QuoteOption option;
  final bool selected;
  final List<String> tags;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = option;
    final muted = TextStyle(fontSize: 16, color: textMuted(context));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.tile + 2),
          side: BorderSide(color: selected ? Brand.accent : Colors.transparent, width: 2.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.tile + 2),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 14, 16, 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Opacity(opacity: o.pickupEtaS == null ? 0.45 : 1, child: ServiceArt(artForCategory(o.category), width: 92)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Row(children: [
                    Text(o.pickupEtaS == null ? 'No drivers nearby' : minutes(o.pickupEtaS!), style: muted),
                    if (o.seats > 0) ...[
                      const SizedBox(width: 10),
                      Icon(Icons.person_outline, size: 18, color: textMuted(context)),
                      Text(' ${o.seats}', style: muted),
                    ],
                  ]),
                  if (selected && o.description.isNotEmpty) Text(o.description, style: muted),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 6, children: [for (final t in tags) _Tag(t)]),
                  ],
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  if (o.discount > 0) const Icon(Icons.bolt, size: 20, color: Brand.offer),
                  Text(cedis(o.total), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ]),
                if (o.discount > 0)
                  Text(cedis(o.fareBeforePromo),
                      style: TextStyle(decoration: TextDecoration.lineThrough, color: textMuted(context), fontSize: 15)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: Brand.accent, borderRadius: BorderRadius.circular(6)),
        child: Text(text.toUpperCase(),
            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
      );
}
