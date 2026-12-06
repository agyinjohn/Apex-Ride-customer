import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'art.dart';
import 'common.dart';
import 'schedule_picker.dart';

/// Scheduled rides that have not started, soonest first, each with change and cancel.
class UpcomingRides extends StatelessWidget {
  const UpcomingRides({super.key, required this.trips, required this.onChanged});
  final List<Trip> trips;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    if (trips.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Padding(padding: EdgeInsets.fromLTRB(24, 12, 24, 4), child: Text('Upcoming', style: AppText.headline)),
      for (final t in trips)
        InkWell(
          onTap: () => _manage(context, t),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
            child: Row(children: [
              ArtTile(artForCategory(t.category), size: 64),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(whenLabel(t.scheduledFor!), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('To ${splitAddress(t.dropoff.address).$1}',
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: textMuted(context))),
                ]),
              ),
              const SizedBox(width: 12),
              Text(cedis(t.fare), style: const TextStyle(fontSize: 18)),
              const Icon(Icons.chevron_right),
            ]),
          ),
        ),
      const Padding(padding: EdgeInsets.symmetric(horizontal: 24), child: Divider()),
    ]);
  }

  static String whenLabel(DateTime at) {
    final now = DateTime.now();
    final time = DateFormat('HH:mm').format(at);
    if (DateUtils.isSameDay(at, now)) return 'Today, $time';
    if (DateUtils.isSameDay(at, now.add(const Duration(days: 1)))) return 'Tomorrow, $time';
    return '${DateFormat('EEE d MMM').format(at)}, $time';
  }

  Future<void> _manage(BuildContext context, Trip t) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHandle(),
            Text(whenLabel(t.scheduledFor!), style: AppText.headline),
            const SizedBox(height: 14),
            RouteSteps(stops: [t.pickup.address, ...t.stops.map((s) => s.address), t.dropoff.address]),
            const SizedBox(height: 10),
            Row(children: [
              PaymentBadge(t.paymentMethod),
              const SizedBox(width: 12),
              Expanded(child: Text(paymentLabels[t.paymentMethod] ?? t.paymentMethod, style: const TextStyle(fontSize: 17))),
              Text(cedis(t.fare), style: AppText.price),
            ]),
            const SizedBox(height: 8),
            Text('We start finding your driver 10 minutes before. The price stays as booked if you change the time.',
                style: TextStyle(fontSize: 14, color: textMuted(c))),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => Navigator.pop(c, 'move'),
              icon: const Icon(Icons.edit_calendar_outlined),
              label: const Text('Change time'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(c, 'cancel'),
              style: TextButton.styleFrom(foregroundColor: Theme.of(c).colorScheme.error),
              child: const Text('Cancel ride'),
            ),
          ]),
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    final api = context.read<Session>().api;
    try {
      if (action == 'move') {
        final when = await pickScheduleTime(context, initial: t.scheduledFor);
        if (when == null) return;
        await api.post('/trips/${t.id}/reschedule', {'scheduledFor': when.toUtc().toIso8601String()});
        if (context.mounted) showInfo(context, 'Moved to ${whenLabel(when)}');
      } else {
        final ok = await confirm(context, 'Cancel this ride?', 'Your ride ${whenLabel(t.scheduledFor!).toLowerCase()} will be cancelled. You will not be charged.',
            yes: 'Cancel ride', no: 'Keep it', danger: true);
        if (!ok) return;
        await api.post('/trips/${t.id}/cancel', {'reason': 'Passenger cancelled a scheduled ride'});
        if (context.mounted) showInfo(context, 'Ride cancelled');
      }
      onChanged();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}
