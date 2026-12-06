import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/push.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'account_tab.dart';
import 'activity_tab.dart';
import 'home_tab.dart';
import 'trip_screen.dart';

/// Space the tabs leave at the bottom so content can scroll clear of the floating bar.
const navClearance = 110.0;

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  final _activity = GlobalKey<ActivityTabState>();
  StreamSubscription<Map<String, dynamic>>? _pushTaps;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _resumeActiveTrip());
    _pushTaps = Push.instance.opened.listen(_openFromNotification);
    _lifecycle = AppLifecycleListener(onResume: _resumeActiveTrip);
  }

  @override
  void dispose() {
    _pushTaps?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  /// If the app was closed mid-trip, or a scheduled ride started meanwhile, jump straight to it.
  Future<void> _resumeActiveTrip() async {
    if (TripScreen.openTripId != null) return;
    try {
      final res = await context.read<Session>().api.get('/trips/active');
      if (res != null && mounted && TripScreen.openTripId == null) {
        _openTrip(Trip.fromJson(Map<String, dynamic>.from(res)));
      }
    } catch (_) {}
  }

  void _openTrip(Trip t) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TripScreen(initial: t)));
  }

  /// A tapped notification: show the trip it is about, or the wallet after a top-up.
  Future<void> _openFromNotification(Map<String, dynamic> data) async {
    final tripId = data['tripId'] as String?;
    if (data['type'] == 'wallet') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen()));
      return;
    }
    if (tripId == null || TripScreen.openTripId == tripId) return;
    try {
      final t = Trip.fromJson(Map<String, dynamic>.from(await context.read<Session>().api.get('/trips/$tripId')));
      if (!mounted) return;
      if (t.isActive) {
        _openTrip(t);
      } else {
        // Finished trips (e.g. to rate one) live in Activity.
        Navigator.of(context).popUntil((r) => r.isFirst);
        _activity.currentState?.reload();
        setState(() => _tab = 1);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _tab, children: [const HomeTab(), ActivityTab(key: _activity), const AccountTab()]),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.only(bottom: 16),
        child: Center(
          heightFactor: 1,
          child: _PillNav(
            index: _tab,
            onTap: (i) {
              if (i == 1 && _tab != 1) _activity.currentState?.reload();
              setState(() => _tab = i);
            },
            items: const [
              (Icons.home_outlined, Icons.home_rounded, 'Home'),
              (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Activity'),
              (Icons.account_circle_outlined, Icons.account_circle, 'Account'),
            ],
          ),
        ),
      ),
    );
  }
}

class _PillNav extends StatelessWidget {
  const _PillNav({required this.index, required this.onTap, required this.items});
  final int index;
  final ValueChanged<int> onTap;
  final List<(IconData, IconData, String)> items;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: (dark ? const Color(0xFF151B26) : Colors.white).withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(40),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.5 : 0.12), blurRadius: 24, offset: const Offset(0, 6))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < items.length; i++)
          Semantics(
            selected: i == index,
            button: true,
            label: items[i].$3,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: 92,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: i == index ? surfaceMuted(context) : Colors.transparent,
                  borderRadius: BorderRadius.circular(32),
                ),
                child: ExcludeSemantics(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(i == index ? items[i].$2 : items[i].$1, size: 28, color: inkOrWhite(context)),
                    const SizedBox(height: 2),
                    Text(items[i].$3,
                        style: TextStyle(
                            fontSize: 13, fontWeight: i == index ? FontWeight.w700 : FontWeight.w500, color: inkOrWhite(context))),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
