import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'home_shell.dart';
import 'place_search_screen.dart';

class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  Future<void> _editName(BuildContext context) async {
    final session = context.read<Session>();
    final ctrl = TextEditingController(text: session.me?['name'] as String? ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(controller: ctrl, autofocus: true, textCapitalization: TextCapitalization.words),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.length < 2) return;
    try {
      await session.updateName(name);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final me = session.me ?? {};
    final rating = me['rating'] as num?;
    final name = (me['name'] as String?) ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(padding: const EdgeInsets.only(bottom: navClearance), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name.isEmpty ? 'Add your name' : name, style: AppText.display),
            const SizedBox(height: 6),
            Row(children: [
              if (rating != null) ...[
                const Icon(Icons.star_rounded, color: Brand.accent, size: 24),
                const SizedBox(width: 4),
                Text(rating.toStringAsFixed(2), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(width: 14),
              ],
              Text('${me['phone'] ?? ''}', style: TextStyle(fontSize: 16, color: textMuted(context))),
            ]),
          ]),
        ),
        if (me['identityVerified'] != true)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Brand.accent.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(Radii.tile)),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(color: Brand.accent, shape: BoxShape.circle),
                child: const Icon(Icons.shield_outlined, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 16),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Enjoy safer rides', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  Text('Identity checks for passengers are coming soon', style: TextStyle(fontSize: 15, color: Brand.accent)),
                ]),
              ),
            ]),
          ),
        const SizedBox(height: 8),
        _row(context, Icons.person_outline, 'Profile', onTap: () => _editName(context)),
        _row(context, Icons.account_balance_wallet_outlined, 'Wallet', page: const WalletScreen()),
        _row(context, Icons.place_outlined, 'Saved places', page: const SavedPlacesScreen()),
        _row(context, Icons.shield_outlined, 'Safety', page: const SafetyInfoScreen()),
        const SizedBox(height: 20),
        const Padding(padding: EdgeInsets.fromLTRB(24, 8, 24, 16), child: Text('Theme', style: AppText.section)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final m in ThemeMode.values)
              _ThemeChoice(mode: m, selected: session.themeMode == m, onTap: () => session.setTheme(m)),
          ]),
        ),
        const SizedBox(height: 28),
        _row(context, Icons.logout, 'Log out', onTap: () async {
          if (await confirm(context, 'Log out?', 'You will need a new SMS code to sign in again.', yes: 'Log out', no: 'Stay signed in')) {
            session.logout();
          }
        }),
      ]),
    );
  }

  Widget _row(BuildContext context, IconData icon, String title, {Widget? page, VoidCallback? onTap}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            minVerticalPadding: 18,
            leading: Icon(icon, size: 28),
            title: Text(title, style: const TextStyle(fontSize: 19)),
            trailing: Icon(Icons.chevron_right, color: textMuted(context)),
            onTap: onTap ?? () => Navigator.push(context, MaterialPageRoute(builder: (_) => page!)),
          ),
          const Divider(),
        ]),
      );
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({required this.mode, required this.selected, required this.onTap});
  final ThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = switch (mode) { ThemeMode.light => 'Light', ThemeMode.dark => 'Dark', _ => 'System' };
    final swatch = switch (mode) {
      ThemeMode.light => Container(decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFE5E7EB), width: 2))),
      ThemeMode.dark => Container(decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle)),
      _ => Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Colors.white, Colors.white, Colors.black, Colors.black],
              stops: [0, 0.5, 0.5, 1],
            ),
          ),
        ),
    };
    return Semantics(
      button: true,
      selected: selected,
      label: '$label theme',
      child: GestureDetector(
        onTap: onTap,
        child: Column(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 84,
            height: 84,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: selected ? Brand.accent : surfaceMuted(context), width: selected ? 5 : 3),
            ),
            child: swatch,
          ),
          const SizedBox(height: 10),
          Text(label, style: TextStyle(fontSize: 16, fontWeight: selected ? FontWeight.w700 : FontWeight.w400)),
        ]),
      ),
    );
  }
}

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  Map<String, dynamic>? _wallet;

  /// A checkout that is open on Paystack: we check it until it is paid or abandoned.
  ({String reference, int amount})? _pending;
  bool _pendingFailed = false;
  Timer? _poll;
  StreamSubscription<Map<String, dynamic>>? _walletEvents;

  @override
  void initState() {
    super.initState();
    _load();
    _walletEvents = context.read<Session>().realtime.walletUpdates.listen((e) {
      if (_pending?.reference == e['reference']) _paid();
      _load();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _walletEvents?.cancel();
    super.dispose();
  }

  void _paid() {
    final p = _pending;
    _poll?.cancel();
    if (!mounted || p == null) return;
    setState(() => _pending = null);
    showInfo(context, '${cedis(p.amount)} added to your wallet');
  }

  Future<void> _checkPending({bool quiet = true}) async {
    final p = _pending;
    if (p == null) return;
    try {
      final res = await context.read<Session>().api.get('/payments/${p.reference}');
      final status = res['status'] as String;
      if (status == 'SUCCESS') {
        _paid();
        await _load();
      } else if (status == 'FAILED') {
        _poll?.cancel();
        if (mounted) setState(() => _pendingFailed = true);
      } else if (!quiet && mounted) {
        showInfo(context, 'Not received yet. A MoMo approval can take a minute.');
      }
    } catch (e) {
      if (!quiet && mounted) showError(context, e);
    }
  }

  Future<void> _load() async {
    try {
      final res = await context.read<Session>().api.get('/wallet');
      if (mounted) setState(() => _wallet = Map<String, dynamic>.from(res));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// Starts a top-up. With Paystack connected, open checkoutUrl; in development the
  /// server's /payments/dev/confirm endpoint simulates a successful MoMo payment.
  Future<void> _topUp(int pesewas) async {
    final api = context.read<Session>().api;
    try {
      final res = await api.post('/wallet/topup', {'amount': pesewas});
      final checkout = res['checkoutUrl'] as String?;
      if (checkout != null) {
        // Paystack's page takes the MoMo or card payment. The server credits the wallet when
        // Paystack confirms it; meanwhile we check every few seconds.
        setState(() {
          _pending = (reference: res['reference'] as String, amount: pesewas);
          _pendingFailed = false;
        });
        _poll?.cancel();
        _poll = Timer.periodic(const Duration(seconds: 4), (t) {
          if (t.tick > 150) t.cancel(); // stop after 10 minutes; "Check payment" still works
          _checkPending();
        });
        await launchUrl(Uri.parse(checkout), mode: LaunchMode.inAppBrowserView);
        return;
      }
      if (!mounted) return;
      final ok = await confirm(context, 'Simulate payment?', 'Paystack is not connected on this server. Simulate a successful MoMo payment of ${cedis(pesewas)}?');
      if (!ok) return;
      await api.post('/payments/dev/confirm/${res['reference']}');
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Widget _pendingCard(({String reference, int amount}) p) {
    final failed = _pendingFailed;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: failed ? Brand.danger.withValues(alpha: 0.08) : surfaceMuted(context),
        borderRadius: BorderRadius.circular(Radii.tile),
      ),
      child: Row(children: [
        if (failed)
          const Icon(Icons.error_outline, color: Brand.danger)
        else
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(failed ? 'Top-up of ${cedis(p.amount)} failed' : 'Waiting for your ${cedis(p.amount)} payment',
                style: AppText.title),
            const SizedBox(height: 2),
            Text(failed ? 'Nothing was charged. You can try again.' : 'Approve the MoMo prompt on your phone.',
                style: TextStyle(color: textMuted(context))),
          ]),
        ),
        if (failed)
          TextButton(onPressed: () => setState(() => _pending = null), child: const Text('Dismiss'))
        else
          TextButton(onPressed: () => _checkPending(quiet: false), child: const Text('Check')),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = _wallet;
    return Scaffold(
      appBar: AppBar(title: const Text('Apex Wallet')),
      body: w == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: Brand.ink, borderRadius: BorderRadius.circular(Radii.card)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Apex Wallet balance', style: TextStyle(color: Colors.white70, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text(cedis(w['balance'] as num),
                        style: AppText.display.copyWith(color: Colors.white, fontSize: 42)),
                    const SizedBox(height: 20),
                    const Text('Top up with Mobile Money', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16)),
                    const SizedBox(height: 10),
                    Row(children: [
                      for (final a in const [2000, 5000, 10000]) ...[
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white.withValues(alpha: 0.12),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 48),
                              padding: EdgeInsets.zero,
                              textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                            onPressed: () => _topUp(a),
                            child: Text('+${cedis(a)}'),
                          ),
                        ),
                        if (a != 10000) const SizedBox(width: 8),
                      ],
                    ]),
                  ]),
                ),
                if (_pending != null) ...[
                  const SizedBox(height: 12),
                  _pendingCard(_pending!),
                ],
                const SizedBox(height: 28),
                const Text('History', style: AppText.section),
                const SizedBox(height: 6),
                if ((w['entries'] as List).isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text('No wallet activity yet.', style: TextStyle(fontSize: 16, color: textMuted(context))),
                  ),
                for (final e in (w['entries'] as List))
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                    leading: IconTile((e['amount'] as num) > 0 ? Icons.south_west : Icons.north_east, size: 48),
                    title: Text(e['description'] as String),
                    subtitle: Text(DateFormat('d MMM, HH:mm').format(DateTime.parse(e['at'] as String).toLocal())),
                    trailing: Text(
                      '${(e['amount'] as num) > 0 ? '+' : ''}${cedis(e['amount'] as num)}',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: (e['amount'] as num) > 0 ? Brand.success : null),
                    ),
                  ),
              ]),
            ),
    );
  }
}

class SavedPlacesScreen extends StatefulWidget {
  const SavedPlacesScreen({super.key});

  @override
  State<SavedPlacesScreen> createState() => _SavedPlacesScreenState();
}

class _SavedPlacesScreenState extends State<SavedPlacesScreen> {
  List<Map<String, dynamic>> _places = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await context.read<Session>().api.get('/me/places') as List;
    if (mounted) setState(() => _places = res.map((r) => Map<String, dynamic>.from(r)).toList());
  }

  Future<void> _add() async {
    final api = context.read<Session>().api;
    final place = await Navigator.push<Place>(context, MaterialPageRoute(builder: (_) => const PlaceSearchScreen(title: 'Add a place')));
    if (place == null || !mounted) return;
    final label = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('Save as'), children: [
        for (final l in const ['Home', 'Work', 'School', 'Gym'])
          SimpleDialogOption(onPressed: () => Navigator.pop(c, l), child: Text(l)),
      ]),
    );
    if (label == null) return;
    try {
      await api.post('/me/places', {'label': label, ...place.toJson()});
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Saved places')),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add), label: const Text('Add a place')),
      ),
      body: _places.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  IconTile(Icons.bookmark_outline, size: 96, color: inkOrWhite(context)),
                  const SizedBox(height: 20),
                  const Text('No saved places', style: AppText.section),
                  const SizedBox(height: 6),
                  Text('Save Home, Work and other places to book them in one tap.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: textMuted(context))),
                ]),
              ),
            )
          : ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: [
              for (final p in _places)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  leading: IconTile(
                    p['label'] == 'Home' ? Icons.home_outlined : p['label'] == 'Work' ? Icons.work_outline : Icons.bookmark_outline,
                    size: 54,
                    color: inkOrWhite(context),
                  ),
                  title: Text(p['label'] as String, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  subtitle: Text(p['address'] as String),
                  trailing: IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final api = context.read<Session>().api;
                      try {
                        await api.delete('/me/places/${p['id']}');
                      } catch (e) {
                        if (context.mounted) showError(context, e);
                      }
                      _load();
                    },
                  ),
                ),
            ]),
    );
  }
}

class SafetyInfoScreen extends StatelessWidget {
  const SafetyInfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.pin_outlined, 'Pickup PIN', 'Your driver can only start the trip with the 4-digit PIN in your app. Check the plate before you get in.'),
      (Icons.ios_share, 'Share your trip', 'Send a live tracking link to friends or family from any active trip.'),
      (Icons.phone_locked_outlined, 'Private calls', 'Calls go through a masked number. Your driver never sees your phone number.'),
      (Icons.sos, 'Emergency button', 'Use Safety during a trip to alert our team with your location, or call 191 for police.'),
      (Icons.verified_outlined, 'Verified drivers', 'Drivers are checked before they can go online. A vehicle change needs re-checking.'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Safety')),
      body: ListView(children: [
        for (final i in items)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            leading: IconTile(i.$1, size: 52, color: Brand.accent),
            title: Text(i.$2, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            subtitle: Text(i.$3),
          ),
      ]),
    );
  }
}
