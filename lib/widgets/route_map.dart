import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../core/models.dart';
import '../core/theme.dart';

/// Map showing pickup, stops, drop-off, the route line and optionally the driver's car.
class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    required this.pickup,
    required this.dropoff,
    this.stops = const [],
    this.polyline,
    this.driver,
    this.driverHeading = 0,
    this.bottomPadding = 0,
  });

  final Place pickup;
  final Place dropoff;
  final List<Place> stops;
  final String? polyline;
  final LatLng? driver;
  final double driverHeading;
  final double bottomPadding;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  GoogleMapController? _controller;

  List<LatLng> get _points {
    final decoded = decodePolyline(widget.polyline);
    return decoded.isNotEmpty ? decoded : [widget.pickup.latLng, ...widget.stops.map((s) => s.latLng), widget.dropoff.latLng];
  }

  @override
  void didUpdateWidget(covariant RouteMap old) {
    super.didUpdateWidget(old);
    if (old.polyline != widget.polyline || old.dropoff.address != widget.dropoff.address) _fit();
  }

  void _fit() {
    final pts = [..._points, if (widget.driver != null) widget.driver!];
    if (_controller == null || pts.isEmpty) return;
    var minLat = pts.first.latitude, maxLat = minLat, minLng = pts.first.longitude, maxLng = minLng;
    for (final p in pts) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }
    _controller!.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(southwest: LatLng(minLat, minLng), northeast: LatLng(maxLat, maxLng)),
      60,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('pickup'),
        position: widget.pickup.latLng,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        infoWindow: InfoWindow(title: 'Pickup', snippet: widget.pickup.address),
      ),
      for (var i = 0; i < widget.stops.length; i++)
        Marker(
          markerId: MarkerId('stop$i'),
          position: widget.stops[i].latLng,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueYellow),
          infoWindow: InfoWindow(title: 'Stop ${i + 1}', snippet: widget.stops[i].address),
        ),
      Marker(
        markerId: const MarkerId('dropoff'),
        position: widget.dropoff.latLng,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        infoWindow: InfoWindow(title: 'Drop-off', snippet: widget.dropoff.address),
      ),
      if (widget.driver != null)
        Marker(
          markerId: const MarkerId('driver'),
          position: widget.driver!,
          rotation: widget.driverHeading,
          flat: true,
          anchor: const Offset(0.5, 0.5),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
          infoWindow: const InfoWindow(title: 'Your driver'),
        ),
    };

    return GoogleMap(
      initialCameraPosition: CameraPosition(target: widget.pickup.latLng, zoom: 13),
      markers: markers,
      polylines: {
        Polyline(polylineId: const PolylineId('route'), points: _points, color: Brand.ink, width: 5),
      },
      padding: EdgeInsets.only(bottom: widget.bottomPadding, top: 40),
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      onMapCreated: (c) {
        _controller = c;
        Future.delayed(const Duration(milliseconds: 300), _fit);
      },
    );
  }
}
