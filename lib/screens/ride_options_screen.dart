import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/route_map.dart';
import 'home_tab.dart';
import 'trip_screen.dart';

const _paymentLabels = {'CASH': 'Cash', 'MOMO': 'Mobile Money', 'WALLET': 'Apex Wallet'};
const _paymentIcons = {'CASH': Icons.payments_outlined, 'MOMO': Icons.phone_android, 'WALLET': Icons.account_balance_wallet_outlined};

/// Shows a locked price per category, like "Apex GH₵39, was GH₵51".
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
  bool _loading = true;
  bool _requesting = false;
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
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SheetHandle(),
          for (final m in _paymentLabels.keys)
            ListTile(
              leading: Icon(_paymentIcons[m]),
              title: Text(_paymentLabels[m]!),
              trailing: m == _payment ? const Icon(Icons.check, color: Brand.accent) : null,
              onTap: () => Navigator.pop(c, m),
            ),
          ListTile(
            leading: const Icon(Icons.local_offer_outlined),
            title: Text(_promoCode == null ? 'Add promo code' : 'Promo: $_promoCode'),
            onTap: () => Navigator.pop(c, 'PROMO'),
          ),
        ]),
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
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Promo code'),
        content: TextField(controller: ctrl, textCapitalization: TextCapitalization.characters, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Apply')),
        ],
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
    setState(() => _requesting = true);
    try {
      final res = await context.read<Session>().api.post('/trips', {
        'quoteId': option.quoteId,
        'paymentMethod': _payment,
        if (_scheduledFor != null) 'scheduledFor': _scheduledFor!.toUtc().toIso8601String(),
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
      showError(context, e);
      if (e.message.contains('expired')) _load();
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _quotes;
    final options = q == null ? <QuoteOption>[] : _visible(q);
    final selected = options.where((o) => o.category == _selected).firstOrNull;

    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: RouteMap(pickup: widget.pickup, dropoff: widget.dropoff, polyline: q?.polyline, bottomPadding: 420),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Material(
              elevation: 3,
              borderRadius: BorderRadius.circular(28),
              child: ListTile(
                leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                title: Text('${widget.pickup.address.split(',').first}  →  ${widget.dropoff.address.split(',').first}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: q == null ? null : Text('${km(q.distanceM)} • ${minutes(q.durationS)}'),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            constraints: const BoxConstraints(maxHeight: 470),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: const [BoxShadow(blurRadius: 16, color: Colors.black26)],
            ),
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (q?.promotionTitle != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: const BoxDecoration(
                      color: Brand.offer,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                    ),
                    child: Text('⚡ ${q!.promotionTitle}', textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                  )
                else
                  const SheetHandle(),
                if (q != null && q.surge > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('High demand: prices are ${q.surge}x', style: TextStyle(color: Colors.orange.shade800)),
                  ),
                Flexible(child: _buildOptions(options)),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(children: [
                    Row(children: [
                      TextButton.icon(
                        onPressed: _choosePayment,
                        icon: Icon(_paymentIcons[_payment]),
                        label: Text('${_paymentLabels[_payment]}${_promoCode != null ? '  •  $_promoCode' : ''}  ▾'),
                      ),
                      const Spacer(),
                      if (widget.mode == BookingMode.schedule && _scheduledFor != null)
                        Text(DateFormat('EEE HH:mm').format(_scheduledFor!), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                    Row(children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: selected == null || _requesting || _loading ? null : _request,
                          child: _requesting
                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : Text(selected == null
                                  ? 'Choose an option'
                                  : widget.mode == BookingMode.schedule
                                      ? (_scheduledFor == null ? 'Pick a time' : 'Schedule ${selected.name}')
                                      : 'Select ${selected.name}'),
                        ),
                      ),
                      if (widget.mode != BookingMode.send) ...[
                        const SizedBox(width: 10),
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: Brand.accent, minimumSize: const Size(54, 54)),
                          onPressed: _pickSchedule,
                          icon: const Icon(Icons.event, color: Colors.white),
                        ),
                      ],
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _buildOptions(List<QuoteOption> options) {
    if (_loading) return const Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator());
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, textAlign: TextAlign.center),
          TextButton(onPressed: _load, child: const Text('Try again')),
        ]),
      );
    }
    return ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), children: [
      for (final o in options)
        Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            border: Border.all(color: o.category == _selected ? Brand.accent : Colors.transparent, width: 2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: ListTile(
            onTap: () => setState(() => _selected = o.category),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            leading: IconTile(categoryIcon(o.category), size: 52),
            title: Text(o.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
            subtitle: Text([
              o.pickupEtaS == null ? 'No drivers nearby' : minutes(o.pickupEtaS!),
              if (o.seats > 0) '${o.seats} seats',
              o.description,
            ].join('  •  ')),
            trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(cedis(o.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              if (o.discount > 0)
                Text(cedis(o.fareBeforePromo),
                    style: TextStyle(decoration: TextDecoration.lineThrough, color: Colors.grey.shade600, fontSize: 13)),
            ]),
          ),
        ),
    ]);
  }
}
