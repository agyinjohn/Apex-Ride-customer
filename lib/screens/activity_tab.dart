import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/art.dart';
import '../widgets/common.dart';
import '../widgets/route_map.dart';
import '../widgets/upcoming_rides.dart';
import 'home_shell.dart';
import 'home_tab.dart';
import 'ride_options_screen.dart';

/// Trip history grouped by month, with service and date filters.
class ActivityTab extends StatefulWidget {
  const ActivityTab({super.key});

  @override
  State<ActivityTab> createState() => ActivityTabState();
}

class ActivityTabState extends State<ActivityTab> {
  /// Reloads from the top, e.g. when the tab is opened after a trip.
  Future<void> reload() => _load(reset: true);

  final _items = <HistoryItem>[];
  var _upcoming = <Trip>[];
  String? _nextBefore;
  bool _loading = false;
  String? _service; // RIDE or DELIVERY
  DateTimeRange? _range;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300 && _nextBefore != null && !_loading) _load();
    });
  }

  Future<void> _loadUpcoming() async {
    try {
      final res = await context.read<Session>().api.get('/trips/scheduled') as List;
      if (mounted) setState(() => _upcoming = res.map((t) => Trip.fromJson(Map<String, dynamic>.from(t))).toList());
    } catch (_) {}
  }

  Future<void> _load({bool reset = false}) async {
    setState(() => _loading = true);
    if (reset) _loadUpcoming();
    try {
      final res = await context.read<Session>().api.get('/trips', query: {
        if (_service != null) 'serviceType': _service!,
        if (_range != null) 'from': _range!.start.toUtc().toIso8601String(),
        if (_range != null) 'to': _range!.end.add(const Duration(days: 1)).toUtc().toIso8601String(),
        if (!reset && _nextBefore != null) 'before': _nextBefore!,
      });
      final items = (res['items'] as List)
          .map((i) => HistoryItem.fromJson(Map<String, dynamic>.from(i)))
          .where((i) => i.status != 'SCHEDULED') // shown under Upcoming
          .toList();
      setState(() {
        if (reset) _items.clear();
        _items.addAll(items);
        _nextBefore = res['nextBefore'] as String?;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _filters() async {
    var service = _service;
    var range = _range;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) {
          Widget dateBox(String hint, DateTime? value) => Expanded(
                child: Material(
                  color: surfaceMuted(c),
                  borderRadius: BorderRadius.circular(Radii.tile),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(Radii.tile),
                    onTap: () async {
                      final r = await showDateRangePicker(context: c, firstDate: DateTime(2024), lastDate: DateTime.now(), initialDateRange: range);
                      if (r != null) setSheet(() => range = r);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                      child: Text(value == null ? hint : DateFormat('d MMM y').format(value),
                          style: TextStyle(fontSize: 17, color: value == null ? textMuted(c) : null)),
                    ),
                  ),
                ),
              );
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(child: Padding(padding: EdgeInsets.only(top: 24), child: Text('Filters', style: AppText.headline))),
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: CircleButton(icon: Icons.close, size: 44, onPressed: () => Navigator.pop(c), tooltip: 'Close'),
                  ),
                ]),
                const SizedBox(height: 24),
                const Text('Services', style: AppText.section),
                const SizedBox(height: 12),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final s in const [('RIDE', 'Rides'), ('DELIVERY', 'Deliveries')])
                    ChoiceChip(
                      label: Text(s.$2),
                      selected: service == s.$1,
                      side: BorderSide(color: service == s.$1 ? Brand.accent : Colors.transparent, width: 1.5),
                      onSelected: (on) => setSheet(() => service = on ? s.$1 : null),
                    ),
                ]),
                const SizedBox(height: 24),
                const Text('Custom dates', style: AppText.section),
                const SizedBox(height: 12),
                Row(children: [dateBox('Start date', range?.start), const SizedBox(width: 12), dateBox('End date', range?.end)]),
                const SizedBox(height: 28),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setSheet(() {
                        service = null;
                        range = null;
                      }),
                      child: const Text('Clear all'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Apply'))),
                ]),
              ]),
            ),
          );
        },
      ),
    );
    if (apply == true) {
      _service = service;
      _range = range;
      _load(reset: true);
    }
  }

  void _rebook(HistoryItem i) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => RideOptionsScreen(
            pickup: i.pickup,
            dropoff: i.dropoff,
            mode: i.serviceType == 'DELIVERY' ? BookingMode.send : BookingMode.ride,
          )),
    );
  }

  Future<void> _rate(HistoryItem i) async {
    final stars = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SheetHandle(),
            const Text('Rate your trip', style: AppText.headline),
            const SizedBox(height: 4),
            Text(i.dropoff.address, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: textMuted(c), fontSize: 16)),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var s = 1; s <= 5; s++)
                IconButton(
                  tooltip: '$s star${s > 1 ? 's' : ''}',
                  onPressed: () => Navigator.pop(c, s),
                  icon: const Icon(Icons.star_outline_rounded, color: Brand.accent, size: 46),
                ),
            ]),
          ]),
        ),
      ),
    );
    if (stars == null || !mounted) return;
    try {
      await context.read<Session>().api.post('/trips/${i.id}/rate', {'stars': stars});
      if (mounted) showInfo(context, 'Thanks for your rating');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _service != null || _range != null;
    final widgets = <Widget>[
      if (!filtered) UpcomingRides(trips: _upcoming, onChanged: () => _load(reset: true)),
    ];
    if (_items.isNotEmpty) widgets.add(_latestCard(_items.first));
    String? month;
    for (final i in _items.skip(1)) {
      final m = DateFormat('MMMM y').format(i.requestedAt);
      final label = i.requestedAt.year == DateTime.now().year ? DateFormat('MMMM').format(i.requestedAt) : m;
      if (m != month) {
        month = m;
        widgets.add(Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 4),
          child: Text(label, style: AppText.headline),
        ));
      } else {
        widgets.add(const Padding(padding: EdgeInsets.symmetric(horizontal: 24), child: Divider()));
      }
      widgets.add(_row(i));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity'),
        actions: [
          Badge(
            isLabelVisible: filtered,
            backgroundColor: Brand.accent,
            smallSize: 10,
            child: CircleButton(icon: Icons.tune, size: 46, onPressed: _filters, tooltip: 'Filters'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: _items.isEmpty && _upcoming.isEmpty && !_loading
            ? ListView(children: [
                const SizedBox(height: 100),
                const Center(child: ArtTile(ArtKind.car, size: 120)),
                const SizedBox(height: 20),
                Text(filtered ? 'No trips match these filters' : 'No trips yet',
                    textAlign: TextAlign.center, style: AppText.section),
                const SizedBox(height: 6),
                Text(filtered ? 'Try clearing the filters.' : 'Your rides and deliveries will show up here.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: textMuted(context))),
              ])
            : ListView(
                controller: _scroll,
                padding: const EdgeInsets.only(bottom: navClearance),
                children: [
                  ...widgets,
                  if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                ],
              ),
      ),
    );
  }

  Widget _latestCard(HistoryItem i) => Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: surfaceCard(context),
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: surfaceMuted(context), width: 1.5),
        ),
        child: Column(children: [
          SizedBox(
            height: 170,
            child: Stack(children: [
              IgnorePointer(child: RouteMap(pickup: i.pickup, dropoff: i.dropoff, polyline: i.polyline, interactive: false, topPadding: 10)),
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: surfaceCard(context),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black12)],
                  ),
                  child: Text('${km(i.distanceM)} • ${minutes(i.durationS)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ]),
          ),
          _row(i, inCard: true),
          if (i.status == 'COMPLETED')
            Padding(
              padding: const EdgeInsets.fromLTRB(96, 0, 16, 18),
              child: Row(children: [
                SoftButton(label: 'Add rating', onPressed: () => _rate(i)),
                const SizedBox(width: 10),
                SoftButton(label: 'Rebook', onPressed: () => _rebook(i)),
              ]),
            ),
        ]),
      );

  Widget _row(HistoryItem i, {bool inCard = false}) {
    final today = DateUtils.isSameDay(i.requestedAt, DateTime.now());
    final when = today ? 'Today, ${DateFormat('HH:mm').format(i.requestedAt)}' : i.when;
    final status = switch (i.status) {
      'SCHEDULED' when i.requestedAt.isAfter(DateTime.now()) => 'Scheduled',
      'CANCELLED' => 'Cancelled',
      'NO_DRIVERS' => 'No drivers',
      _ => null,
    };
    final done = i.status == 'COMPLETED';
    return InkWell(
      onTap: done ? () => _rebook(i) : null,
      child: Padding(
        padding: EdgeInsets.fromLTRB(inCard ? 16 : 24, 14, inCard ? 16 : 24, 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ArtTile(artForCategory(i.category), size: 64, faded: !done && status != 'Scheduled'),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.dropoff.address, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
              const SizedBox(height: 2),
              Text(status == null ? when : '$when · $status', style: TextStyle(fontSize: 15, color: textMuted(context))),
            ]),
          ),
          const SizedBox(width: 12),
          Text(cedis(done ? i.fare : 0), style: TextStyle(fontSize: 18, color: done ? null : textMuted(context))),
        ]),
      ),
    );
  }
}
