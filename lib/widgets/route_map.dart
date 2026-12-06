import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../core/models.dart';
import '../core/theme.dart';

/// A label shown above a map pin, such as ("Pickup", "4 min").
typedef PinLabel = (String title, String value);

/// Map showing pickup, stops, drop-off, the route line and optionally the driver's car.
class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    required this.pickup,
    required this.dropoff,
    this.stops = const [],
    this.reachedStops = const {},
    this.polyline,
    this.driver,
    this.driverHeading = 0,
    this.bottomPadding = 0,
    this.topPadding = 40,
    this.pickupLabel,
    this.dropoffLabel,
    this.showPickup = true,
    this.interactive = true,
  });

  final Place pickup;
  final Place dropoff;
  final List<Place> stops;
  final Set<int> reachedStops;
  final String? polyline;
  final LatLng? driver;
  final double driverHeading;
  final double bottomPadding, topPadding;
  final PinLabel? pickupLabel, dropoffLabel;
  final bool showPickup;
  final bool interactive;

  @override
  State<RouteMap> createState() => RouteMapState();
}

class RouteMapState extends State<RouteMap> {
  GoogleMapController? _controller;
  final _icons = <String, BitmapDescriptor>{};

  List<LatLng> get _points {
    final decoded = decodePolyline(widget.polyline);
    return decoded.isNotEmpty ? decoded : [widget.pickup.latLng, ...widget.stops.map((s) => s.latLng), widget.dropoff.latLng];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadIcons();
  }

  @override
  void didUpdateWidget(covariant RouteMap oldWidget) {
    final old = oldWidget;
    super.didUpdateWidget(old);
    if (old.polyline != widget.polyline ||
        old.dropoff.address != widget.dropoff.address ||
        old.showPickup != widget.showPickup ||
        (old.bottomPadding - widget.bottomPadding).abs() > 40 ||
        _driverMovedFar) {
      fit();
    }
    if (old.pickupLabel != widget.pickupLabel || old.dropoffLabel != widget.dropoffLabel || old.stops.length != widget.stops.length) {
      _loadIcons();
    }
  }

  Future<void> _loadIcons() async {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final wanted = <String, Future<BitmapDescriptor>>{
      'pickup': MarkerArt.pin(label: widget.pickupLabel, color: Brand.accent, dpr: dpr),
      'dropoff': MarkerArt.pin(label: widget.dropoffLabel, color: Brand.ink, dpr: dpr, square: true),
      'stop': MarkerArt.stop(reached: false, dpr: dpr),
      'stopDone': MarkerArt.stop(reached: true, dpr: dpr),
      'car': MarkerArt.car(dpr: dpr),
    };
    for (final e in wanted.entries) {
      try {
        _icons[e.key] = await e.value;
      } catch (_) {
        // Fall back to the default pin if drawing fails on this platform.
      }
    }
    if (mounted) setState(() {});
  }

  LatLng? _fittedDriver;

  /// True once the driver has moved far enough from where the camera last framed them.
  bool get _driverMovedFar {
    final d = widget.driver;
    if (d == null) return false;
    return _fittedDriver == null || distanceM(_fittedDriver!, d) > 250;
  }

  /// Frames the route, or the current leg when the driver is known.
  Future<void> fit() async {
    _fittedDriver = widget.driver;
    // With a driver on the map, frame the current leg: driver to pickup, then driver to drop-off.
    final d = widget.driver;
    final pts = d != null
        ? [
            d,
            if (widget.showPickup) widget.pickup.latLng else ...[...widget.stops.map((s) => s.latLng), widget.dropoff.latLng]
          ]
        : widget.showPickup
            ? _points
            : [...widget.stops.map((s) => s.latLng), widget.dropoff.latLng];
    if (_controller == null || pts.isEmpty) return;
    var minLat = pts.first.latitude, maxLat = minLat, minLng = pts.first.longitude, maxLng = minLng;
    for (final p in pts) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }
    // Keep the route clear of the panels drawn over the map (top bar, bottom sheet).
    // GoogleMap.padding would do this on phones but is ignored on the web, so instead: widen the
    // bounds evenly so the route fits the uncovered height, then slide the camera so the route
    // sits in the middle of that uncovered area. Even widening survives the web map's whole-step zoom.
    final height = context.size?.height ?? 0;
    final top = widget.topPadding, bottom = widget.bottomPadding;
    if (height > 0) {
      final visible = math.max(120.0, height - top - bottom);
      final span = math.max(maxLat - minLat, 0.003);
      final extra = span * (height / visible - 1) / 2;
      minLat -= extra;
      maxLat += extra;
    }
    final c = _controller!;
    await c.moveCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(southwest: LatLng(minLat, minLng), northeast: LatLng(maxLat, maxLng)),
      40,
    ));
    if (height > 0 && bottom != top) await c.moveCamera(CameraUpdate.scrollBy(0, (bottom - top) / 2));
  }

  BitmapDescriptor _icon(String key, double hue) => _icons[key] ?? BitmapDescriptor.defaultMarkerWithHue(hue);

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>{
      if (widget.showPickup)
        Marker(
          markerId: const MarkerId('pickup'),
          position: widget.pickup.latLng,
          icon: _icon('pickup', BitmapDescriptor.hueOrange),
          anchor: _icons.containsKey('pickup') ? MarkerArt.pinAnchor(widget.pickupLabel != null) : const Offset(0.5, 1),
          zIndexInt: 2,
          consumeTapEvents: true,
        ),
      for (var i = 0; i < widget.stops.length; i++)
        Marker(
          markerId: MarkerId('stop$i'),
          position: widget.stops[i].latLng,
          icon: _icon(widget.reachedStops.contains(i) ? 'stopDone' : 'stop', BitmapDescriptor.hueYellow),
          anchor: const Offset(0.5, 0.5),
          zIndexInt: 1,
          consumeTapEvents: true,
        ),
      Marker(
        markerId: const MarkerId('dropoff'),
        position: widget.dropoff.latLng,
        icon: _icon('dropoff', BitmapDescriptor.hueRed),
        anchor: _icons.containsKey('dropoff') ? MarkerArt.pinAnchor(widget.dropoffLabel != null) : const Offset(0.5, 1),
        zIndexInt: 2,
        consumeTapEvents: true,
      ),
      if (widget.driver != null)
        Marker(
          markerId: const MarkerId('driver'),
          position: widget.driver!,
          rotation: widget.driverHeading,
          flat: true,
          anchor: const Offset(0.5, 0.5),
          icon: _icon('car', BitmapDescriptor.hueAzure),
          zIndexInt: 3,
          consumeTapEvents: true,
        ),
    };

    return GoogleMap(
      initialCameraPosition: CameraPosition(target: widget.pickup.latLng, zoom: 13),
      markers: markers,
      style: isDark(context) ? _darkStyle : _lightStyle,
      polylines: {
        Polyline(
          polylineId: const PolylineId('route'),
          points: _points,
          color: isDark(context) ? Colors.white : Brand.ink,
          width: 5,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
      },
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
      scrollGesturesEnabled: widget.interactive,
      zoomGesturesEnabled: widget.interactive,
      rotateGesturesEnabled: widget.interactive,
      tiltGesturesEnabled: false,
      onMapCreated: (c) {
        _controller = c;
        Future.delayed(const Duration(milliseconds: 300), fit);
      },
    );
  }
}

/// Map pins drawn in code, cached by their content.
class MarkerArt {
  static final _cache = <String, Future<BitmapDescriptor>>{};

  static const _labelW = 92.0, _boxH = 56.0, _pointer = 8.0, _gap = 4.0, _dot = 24.0;

  /// Where the pin's dot sits, as a fraction of the image.
  static Offset pinAnchor(bool labelled) {
    if (!labelled) return const Offset(0.5, 0.5);
    const h = _boxH + _pointer + _gap + _dot;
    return const Offset(0.5, (h - _dot / 2) / h);
  }

  static Future<BitmapDescriptor> pin({PinLabel? label, required Color color, required double dpr, bool square = false}) =>
      _cache.putIfAbsent('pin|$label|${color.toARGB32()}|$square|$dpr', () async {
        if (label == null) {
          return _draw(const Size(_dot, _dot), dpr, (c) => _endpoint(c, const Offset(_dot / 2, _dot / 2), color, square));
        }
        final title = _text(label.$1, 13, FontWeight.w500, Colors.white.withValues(alpha: 0.85));
        final value = _text(label.$2, 22, FontWeight.w800, Colors.white);
        final w = math.max(_labelW, math.max(title.width, value.width) + 28);
        const h = _boxH + _pointer + _gap + _dot;
        return _draw(Size(w, h), dpr, (c) {
          final box = RRect.fromLTRBR(0, 0, w, _boxH, const Radius.circular(12));
          c.drawRRect(box, Paint()..color = color);
          final tip = Path()
            ..moveTo(w / 2 - 9, _boxH - 0.5)
            ..lineTo(w / 2, _boxH + _pointer)
            ..lineTo(w / 2 + 9, _boxH - 0.5)
            ..close();
          c.drawPath(tip, Paint()..color = color);
          title.paint(c, Offset((w - title.width) / 2, 7));
          value.paint(c, Offset((w - value.width) / 2, 23));
          _endpoint(c, Offset(w / 2, h - _dot / 2), color, square);
        });
      });

  static Future<BitmapDescriptor> stop({required bool reached, required double dpr}) => _cache.putIfAbsent('stop|$reached|$dpr', () {
        return _draw(const Size(20, 20), dpr, (c) {
          c.drawCircle(const Offset(10, 10), 9, Paint()..color = Colors.white);
          c.drawCircle(
              const Offset(10, 10),
              7.5,
              Paint()
                ..color = reached ? const Color(0xFF9CA3AF) : Brand.ink
                ..style = PaintingStyle.stroke
                ..strokeWidth = 3);
        });
      });

  /// A top-down car, pointing up, for the driver's live position.
  static Future<BitmapDescriptor> car({required double dpr}) => _cache.putIfAbsent('car|$dpr', () {
        return _draw(const Size(30, 50), dpr, (c) {
          c.drawRRect(RRect.fromLTRBR(3, 3, 29, 49, const Radius.circular(9)), Paint()..color = const Color(0x33000000));
          final body = RRect.fromLTRBR(2, 1, 28, 47, const Radius.circular(9));
          c.drawRRect(body, Paint()..color = Colors.white);
          c.drawRRect(
              body,
              Paint()
                ..color = const Color(0xFFB8BEC6)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1);
          final glass = Paint()..color = const Color(0xFF1E2633);
          c.drawRRect(RRect.fromLTRBR(6, 12, 24, 20, const Radius.circular(3)), glass); // windscreen
          c.drawRRect(RRect.fromLTRBR(7, 34, 23, 39, const Radius.circular(2)), glass); // rear window
          c.drawRect(const Rect.fromLTRB(13, 21, 17, 33), Paint()..color = Brand.accent);
          c.drawRRect(RRect.fromLTRBR(5, 2.5, 10, 5, const Radius.circular(1)), Paint()..color = const Color(0xFFFFE7A3));
          c.drawRRect(RRect.fromLTRBR(20, 2.5, 25, 5, const Radius.circular(1)), Paint()..color = const Color(0xFFFFE7A3));
        });
      });

  static void _endpoint(Canvas c, Offset o, Color color, bool square) {
    const r = _dot / 2;
    if (square) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCircle(center: o, radius: r - 1), const Radius.circular(5)), Paint()..color = color);
      c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCircle(center: o, radius: 4.5), const Radius.circular(1.5)), Paint()..color = Colors.white);
    } else {
      c.drawCircle(o, r, Paint()..color = Colors.white);
      c.drawCircle(o, r - 2.5, Paint()..color = color);
      c.drawCircle(o, 4.5, Paint()..color = Colors.white);
    }
  }

  static TextPainter _text(String s, double size, FontWeight weight, Color color) => TextPainter(
        text: TextSpan(text: s, style: TextStyle(fontSize: size, fontWeight: weight, color: color, height: 1.1)),
        textDirection: TextDirection.ltr,
      )..layout();

  static Future<BitmapDescriptor> _draw(Size size, double dpr, void Function(Canvas) paint) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(dpr);
    paint(canvas);
    final image = await recorder.endRecording().toImage((size.width * dpr).ceil(), (size.height * dpr).ceil());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), imagePixelRatio: dpr);
  }
}

/// A calm map: fewer business pins and softer roads, so the route stands out.
const _lightStyle = '''
[
  {"featureType":"poi.business","stylers":[{"visibility":"off"}]},
  {"featureType":"poi","elementType":"labels.icon","stylers":[{"saturation":-100},{"lightness":30}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"saturation":-100},{"lightness":20}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#dfe3e8"}]},
  {"featureType":"transit","elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#f5f6f7"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#a9d8f0"}]}
]
''';

const _darkStyle = '''
[
  {"elementType":"geometry","stylers":[{"color":"#1b2230"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#8a94a6"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#1b2230"}]},
  {"featureType":"poi.business","stylers":[{"visibility":"off"}]},
  {"featureType":"poi","elementType":"labels.icon","stylers":[{"saturation":-100},{"lightness":-40}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#2a3343"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#38445a"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#0e1a2b"}]}
]
''';
