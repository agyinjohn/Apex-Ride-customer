import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import 'account_tab.dart';
import 'activity_tab.dart';
import 'home_tab.dart';
import 'trip_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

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
      body: IndexedStack(index: _tab, children: const [HomeTab(), ActivityTab(), AccountTab()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Activity'),
          NavigationDestination(icon: Icon(Icons.account_circle_outlined), selectedIcon: Icon(Icons.account_circle), label: 'Account'),
        ],
      ),
    );
  }
}
