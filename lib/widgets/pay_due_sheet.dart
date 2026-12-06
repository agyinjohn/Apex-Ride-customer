import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'common.dart';

/// Pays what the passenger owes for a MoMo trip (charged to their balance at drop-off).
/// Returns true once the payment is confirmed.
Future<bool> showPayDueSheet(BuildContext context, {required int amount, String? tripId, String? title}) async {
  final paid = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => PayDueSheet(amount: amount, tripId: tripId, title: title),
  );
  return paid ?? false;
}

enum _Stage { start, waiting, simulate }

class PayDueSheet extends StatefulWidget {
  const PayDueSheet({super.key, required this.amount, this.tripId, this.title});
  final int amount;
  final String? tripId;
  final String? title;

  @override
  State<PayDueSheet> createState() => _PayDueSheetState();
}

class _PayDueSheetState extends State<PayDueSheet> {
  _Stage _stage = _Stage.start;
  bool _busy = false;
  bool _failed = false;
  String? _error; // shown in the sheet: a snackbar would be hidden behind it
  String? _reference;
  String? _checkoutUrl;
  Timer? _poll;
  StreamSubscription<Map<String, dynamic>>? _walletEvents;

  ApiClient get _api => context.read<Session>().api;

  @override
  void initState() {
    super.initState();
    _walletEvents = context.read<Session>().realtime.walletUpdates.listen((e) {
      if (e['reference'] == _reference) _done();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _walletEvents?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
      _failed = false;
    });
    try {
      final res = Map<String, dynamic>.from(await _api.post('/payments/outstanding', {if (widget.tripId != null) 'tripId': widget.tripId}));
      _reference = res['reference'] as String;
      _checkoutUrl = res['checkoutUrl'] as String?;
      if (_checkoutUrl == null) {
        setState(() => _stage = _Stage.simulate);
      } else {
        setState(() => _stage = _Stage.waiting);
        _poll?.cancel();
        _poll = Timer.periodic(const Duration(seconds: 4), (_) => _check(quiet: true));
        await _open();
      }
    } catch (e) {
      // Paid meanwhile (e.g. on another phone): nothing left to pay.
      if (e is ApiException && e.status == 400 && e.message.contains('nothing to pay')) return _done();
      setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open() async {
    final url = _checkoutUrl;
    if (url != null && !await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView) && mounted) {
      setState(() => _error = 'Could not open the payment page');
    }
  }

  Future<void> _check({bool quiet = false}) async {
    final ref = _reference;
    if (ref == null) return;
    if (!quiet) setState(() => _busy = true);
    try {
      final status = (await _api.get('/payments/$ref'))['status'] as String;
      if (!mounted) return;
      if (status == 'SUCCESS') return _done();
      if (status == 'FAILED') {
        _poll?.cancel();
        setState(() => _failed = true);
      } else if (!quiet) {
        setState(() => _error = 'Not received yet. A MoMo approval can take a minute.');
      }
    } catch (e) {
      if (!quiet && mounted) setState(() => _error = _message(e));
    } finally {
      if (!quiet && mounted) setState(() => _busy = false);
    }
  }

  Future<void> _simulate() async {
    setState(() => _busy = true);
    try {
      await _api.post('/payments/dev/confirm/$_reference');
      _done();
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _done() {
    _poll?.cancel();
    if (mounted) Navigator.of(context).pop(true);
  }

  static String _message(Object e) => e is ApiException ? e.message : 'Something went wrong. Please try again.';

  @override
  Widget build(BuildContext context) {
    final amount = cedis(widget.amount);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SheetHandle(),
          ...switch (_stage) {
            _Stage.start => [
                Text(widget.title ?? 'Pay for your trip', style: AppText.headline),
                const SizedBox(height: 6),
                Text(
                    widget.title == null
                        ? 'You chose Mobile Money. Pay now to finish this trip.'
                        : 'Your last trip was set to Mobile Money and is not paid yet. Pay it to book again.',
                    style: TextStyle(fontSize: 16, color: textMuted(context))),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: surfaceMuted(context), borderRadius: BorderRadius.circular(Radii.tile)),
                  child: Row(children: [
                    const PaymentBadge('MOMO'),
                    const SizedBox(width: 14),
                    const Expanded(child: Text('Amount to pay', style: AppText.title)),
                    Text(amount, style: AppText.price),
                  ]),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : _start,
                  child: _busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                      : Text('Pay $amount with MoMo'),
                ),
                const SizedBox(height: 8),
                Text('MTN MoMo, Telecel Cash, AirtelTigo Money or card, through Paystack.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: textMuted(context))),
              ],
            _Stage.waiting => [
                Text(_failed ? 'Payment failed' : 'Approve the payment', style: AppText.headline),
                const SizedBox(height: 6),
                Text(
                  _failed
                      ? 'Nothing was taken from your account. Please try again.'
                      : 'Finish on the Paystack page. For MoMo, approve the prompt on your phone.',
                  style: TextStyle(fontSize: 16, color: textMuted(context)),
                ),
                const SizedBox(height: 24),
                if (_failed)
                  FilledButton(onPressed: _busy ? null : _start, child: const Text('Try again'))
                else ...[
                  const Center(child: CircularProgressIndicator()),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: _busy ? null : () => _check(), child: const Text('I have paid')),
                  const SizedBox(height: 8),
                  SoftButton(label: 'Open payment page again', onPressed: _open),
                ],
              ],
            _Stage.simulate => [
                const Text('Payments are not set up', style: AppText.headline),
                const SizedBox(height: 6),
                Text('This server has no Paystack account yet. In development you can mark $amount as paid.',
                    style: TextStyle(fontSize: 16, color: textMuted(context))),
                const SizedBox(height: 20),
                FilledButton(onPressed: _busy ? null : _simulate, child: const Text('Simulate payment')),
              ],
          },
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Brand.danger)),
            ),
          const SizedBox(height: 4),
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(widget.title == null ? 'Pay later' : 'Not now')),
        ]),
      ),
    );
  }
}
