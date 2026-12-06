import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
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

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(children: [
        ListTile(
          contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          title: Text((me['name'] as String?) ?? 'Add your name', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          subtitle: Text('${me['phone'] ?? ''}${rating != null ? '   ★ ${rating.toStringAsFixed(2)}' : ''}'),
          trailing: IconButton.filledTonal(onPressed: () => _editName(context), icon: const Icon(Icons.edit_outlined)),
        ),
        if (me['identityVerified'] != true)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Brand.accent.withOpacity(0.1), borderRadius: BorderRadius.circular(16)),
            child: const Row(children: [
              Icon(Icons.verified_user_outlined, color: Brand.accent, size: 36),
              SizedBox(width: 12),
              Expanded(child: Text('Verify your identity for safer rides', style: TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
        _tile(context, Icons.account_balance_wallet_outlined, 'Wallet', const WalletScreen()),
        _tile(context, Icons.place_outlined, 'Saved places', const SavedPlacesScreen()),
        _tile(context, Icons.shield_outlined, 'Safety', const SafetyInfoScreen()),
        const Divider(),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: Text('Theme', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('System')),
              ButtonSegment(value: ThemeMode.light, label: Text('Light')),
              ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
            ],
            selected: {session.themeMode},
            onSelectionChanged: (s) => session.setTheme(s.first),
          ),
        ),
        const SizedBox(height: 16),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('Log out'),
          onTap: () async {
            if (await confirm(context, 'Log out?', 'You will need a new SMS code to sign in again.')) session.logout();
          },
        ),
      ]),
    );
  }

  Widget _tile(BuildContext context, IconData icon, String title, Widget page) => ListTile(
        leading: Icon(icon),
        title: Text(title, style: const TextStyle(fontSize: 17)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
      );
}

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  Map<String, dynamic>? _wallet;

  @override
  void initState() {
    super.initState();
    _load();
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
      if (res['checkoutUrl'] == null) {
        final ok = await confirm(context, 'Simulate payment?', 'Paystack is not connected on this server. Simulate a successful MoMo payment of ${cedis(pesewas)}?');
        if (!ok) return;
        await api.post('/payments/dev/confirm/${res['reference']}');
      }
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = _wallet;
    return Scaffold(
      appBar: AppBar(title: const Text('Apex Wallet')),
      body: w == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(20), children: [
              Text('Balance', style: TextStyle(color: Colors.grey.shade600)),
              Text(cedis(w['balance'] as num), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              const Text('Top up with Mobile Money', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final a in const [2000, 5000, 10000]) ActionChip(label: Text(cedis(a)), onPressed: () => _topUp(a)),
              ]),
              const SizedBox(height: 24),
              const Text('History', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              for (final e in (w['entries'] as List))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(e['description'] as String),
                  subtitle: Text(DateFormat('d MMM, HH:mm').format(DateTime.parse(e['at'] as String).toLocal())),
                  trailing: Text(
                    '${(e['amount'] as num) > 0 ? '+' : ''}${cedis(e['amount'] as num)}',
                    style: TextStyle(fontWeight: FontWeight.w700, color: (e['amount'] as num) > 0 ? Brand.success : null),
                  ),
                ),
            ]),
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
      floatingActionButton: FloatingActionButton(onPressed: _add, child: const Icon(Icons.add)),
      body: ListView(children: [
        for (final p in _places)
          ListTile(
            leading: Icon(p['label'] == 'Home' ? Icons.home_outlined : p['label'] == 'Work' ? Icons.work_outline : Icons.place_outlined),
            title: Text(p['label'] as String),
            subtitle: Text(p['address'] as String),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                await context.read<Session>().api.delete('/me/places/${p['id']}');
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
        for (final i in items) ListTile(leading: Icon(i.$1, color: Brand.accent), title: Text(i.$2), subtitle: Text(i.$3)),
      ]),
    );
  }
}
