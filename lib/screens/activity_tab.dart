import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/route_map.dart';
import 'home_tab.dart';
import 'ride_options_screen.dart';

/// Trip history grouped by month, with service and date filters.
class ActivityTab extends StatefulWidget {
  const ActivityTab({super.key});

  @override
  State<ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<ActivityTab> {
  final _items = <HistoryItem>[];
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

  Future<void> _load({bool reset = false}) async {
    setState(() => _loading = true);
    try {
      final res = await context.read<Session>().api.get('/trips', query: {
        if (_service != null) 'serviceType': _service!,
        if (_range != null) 'from': _range!.start.toUtc().toIso8601String(),
        if (_range != null) 'to': _range!.end.add(const Duration(days: 1)).toUtc().toIso8601String(),
        if (!reset && _nextBefore != null) 'before': _nextBefore!,
      });
      final items = (res['items'] as List).map((i) => HistoryItem.fromJson(Map<String, dynamic>.from(i))).toList();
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
        builder: (c, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Filters', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              const Text('Services', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final s in const [('RIDE', 'Rides'), ('DELIVERY', 'Deliveries')])
                  ChoiceChip(label: Text(s.$2), selected: service == s.$1, onSelected: (on) => setSheet(() => service = on ? s.$1 : null)),
              ]),
              const SizedBox(height: 16),
              const Text('Dates', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.date_range),
                label: Text(range == null
                    ? 'Any date'
                    : '${DateFormat('d MMM').format(range!.start)} to ${DateFormat('d MMM').format(range!.end)}'),
                onPressed: () async {
                  final r = await showDateRangePicker(context: c, firstDate: DateTime(2024), lastDate: DateTime.now());
                  if (r != null) setSheet(() => range = r);
                },
              ),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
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
        ),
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
    final stars = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('Rate your driver'), children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var s = 1; s <= 5; s++)
            IconButton(onPressed: () => Navigator.pop(c, s), icon: const Icon(Icons.star_rounded, color: Brand.accent, size: 36)),
        ]),
      ]),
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
    final widgets = <Widget>[];
    if (_items.isNotEmpty) widgets.add(_latestCard(_items.first));
    String? month;
    for (final i in _items.skip(1)) {
      final m = DateFormat('MMMM y').format(i.requestedAt);
      final label = i.requestedAt.year == DateTime.now().year ? DateFormat('MMMM').format(i.requestedAt) : m;
      if (m != month) {
        month = m;
        widgets.add(Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Text(label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ));
      }
      widgets.add(_row(i));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity'),
        actions: [IconButton.filledTonal(onPressed: _filters, icon: const Icon(Icons.tune)), const SizedBox(width: 12)],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: _items.isEmpty && !_loading
            ? ListView(children: const [SizedBox(height: 120), Center(child: Text('No trips yet'))])
            : ListView(controller: _scroll, children: [...widgets, if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))]),
      ),
    );
  }

  Widget _latestCard(HistoryItem i) => Card(
        margin: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: surfaceMuted(context))),
        elevation: 0,
        child: Column(children: [
          SizedBox(
            height: 170,
            child: Stack(children: [
              IgnorePointer(child: RouteMap(pickup: i.pickup, dropoff: i.dropoff, polyline: i.polyline)),
              Positioned(
                left: 12,
                top: 12,
                child: Chip(label: Text('${km(i.distanceM)} • ${minutes(i.durationS)}', style: const TextStyle(fontWeight: FontWeight.w600))),
              ),
            ]),
          ),
          _row(i, padded: false),
          if (i.status == 'COMPLETED')
            Padding(
              padding: const EdgeInsets.fromLTRB(84, 0, 16, 16),
              child: Row(children: [
                FilledButton.tonal(onPressed: () => _rate(i), child: const Text('Add rating')),
                const SizedBox(width: 8),
                FilledButton.tonal(onPressed: () => _rebook(i), child: const Text('Rebook')),
              ]),
            ),
        ]),
      );

  Widget _row(HistoryItem i, {bool padded = true}) => ListTile(
        contentPadding: EdgeInsets.symmetric(horizontal: padded ? 20 : 16, vertical: 6),
        leading: IconTile(categoryIcon(i.category), size: 56),
        title: Text(i.dropoff.address, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        subtitle: Text([
          i.status == 'SCHEDULED' && i.requestedAt.isAfter(DateTime.now()) ? 'Scheduled' : i.when,
          if (i.status == 'CANCELLED') 'Cancelled',
          if (i.status == 'NO_DRIVERS') 'No drivers',
        ].join(' • ')),
        trailing: Text(cedis(i.fare), style: const TextStyle(fontSize: 16)),
        onTap: i.status == 'COMPLETED' ? () => _rebook(i) : null,
      );
}
