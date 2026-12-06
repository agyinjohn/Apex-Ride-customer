import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _resumeActiveTrip());
  }

  /// If the app was closed mid-trip, jump straight back to it.
  Future<void> _resumeActiveTrip() async {
    try {
      final res = await context.read<Session>().api.get('/trips/active');
      if (res != null && mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => TripScreen(initial: Trip.fromJson(Map<String, dynamic>.from(res)))));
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
