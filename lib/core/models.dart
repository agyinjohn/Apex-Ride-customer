import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';

/// Formats pesewas as cedis, e.g. 3900 -> GH₵39, 3950 -> GH₵39.50.
String cedis(num? pesewas) {
  final p = (pesewas ?? 0).round();
  return 'GH₵${p % 100 == 0 ? (p ~/ 100).toString() : (p / 100).toStringAsFixed(2)}';
}

String minutes(num seconds) => '${(seconds / 60).ceil()} min';
String km(num metres) => '${(metres / 1000).toStringAsFixed(1)} km';

class Place {
  const Place(this.address, this.lat, this.lng);
  final String address;
  final double lat;
  final double lng;

  LatLng get latLng => LatLng(lat, lng);
  Map<String, dynamic> toJson() => {'address': address, 'lat': lat, 'lng': lng};

  factory Place.fromJson(Map<String, dynamic> j) =>
      Place(j['address'] as String, (j['lat'] as num).toDouble(), (j['lng'] as num).toDouble());
}

class QuoteOption {
  QuoteOption.fromJson(Map<String, dynamic> j)
      : quoteId = j['quoteId'],
        category = j['category'],
        serviceType = j['serviceType'],
        name = j['name'],
        description = j['description'],
        seats = j['seats'] ?? 0,
        pickupEtaS = j['pickupEtaS'],
        total = j['total'],
        fareBeforePromo = j['fareBeforePromo'],
        discount = j['discount'];

  final String quoteId, category, serviceType, name, description;
  final int seats, total, fareBeforePromo, discount;
  final int? pickupEtaS;

  bool get isDelivery => serviceType == 'DELIVERY';
}

class QuoteResult {
  QuoteResult.fromJson(Map<String, dynamic> j)
      : distanceM = j['distanceM'],
        durationS = j['durationS'],
        polyline = j['polyline'],
        surge = (j['surgeMultiplier'] as num).toDouble(),
        promotionTitle = (j['promotion'] as Map?)?['title'],
        expiresAt = DateTime.parse(j['expiresAt']),
        options = (j['options'] as List).map((o) => QuoteOption.fromJson(Map<String, dynamic>.from(o))).toList();

  final int distanceM, durationS;
  final String? polyline, promotionTitle;
  final double surge;
  final DateTime expiresAt;
  final List<QuoteOption> options;
}

class Vehicle {
  Vehicle.fromJson(Map<String, dynamic> j)
      : make = j['make'],
        model = j['model'],
        color = j['color'],
        plate = j['plate'];
  final String make, model, color, plate;
}

class DriverInfo {
  DriverInfo.fromJson(Map<String, dynamic> j)
      : name = j['name'] ?? 'Driver',
        rating = (j['rating'] as num?)?.toDouble(),
        verified = j['verified'] == true,
        vehicle = j['vehicle'] == null ? null : Vehicle.fromJson(Map<String, dynamic>.from(j['vehicle']));
  final String name;
  final double? rating;
  final bool verified;
  final Vehicle? vehicle;
}

class Trip {
  Trip.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        code = j['code'],
        status = j['status'],
        category = j['category'],
        serviceType = j['serviceType'],
        paymentMethod = j['paymentMethod'],
        fare = j['fare'] ?? 0,
        amountDue = j['amountDue'] ?? 0,
        discount = j['discount'] ?? 0,
        pickup = Place.fromJson(Map<String, dynamic>.from(j['pickup'])),
        dropoff = Place.fromJson(Map<String, dynamic>.from(j['dropoff'])),
        stops = ((j['stops'] as List?) ?? []).map((s) => Place.fromJson(Map<String, dynamic>.from(s))).toList(),
        reachedStops = {
          for (final (i, s) in ((j['stops'] as List?) ?? []).indexed)
            if ((s as Map)['reachedAt'] != null) i,
        },
        distanceM = j['distanceM'] ?? 0,
        durationS = j['durationS'] ?? 0,
        polyline = j['polyline'],
        pickupPin = j['pickupPin'],
        delivery = j['delivery'] == null ? null : DeliveryInfo.fromJson(Map<String, dynamic>.from(j['delivery'])),
        scheduledFor = _date(j['scheduledFor']),
        startedAt = _date(j['startedAt']),
        cancelledBy = j['cancelledBy'],
        cancelReason = j['cancelReason'],
        cancellationFee = j['cancellationFee'] ?? 0,
        cancelFeeNow = j['cancelFeeNow'] ?? 0,
        driver = j['driver'] == null ? null : DriverInfo.fromJson(Map<String, dynamic>.from(j['driver']));

  final String id, code, status, category, serviceType, paymentMethod;
  final int fare, discount, distanceM, durationS;

  /// For a finished MoMo trip: what is still to pay (0 once paid).
  final int amountDue;
  final Place pickup, dropoff;
  final List<Place> stops;
  final Set<int> reachedStops;
  final String? polyline, pickupPin, cancelledBy, cancelReason;

  /// Fee charged when this trip was cancelled late or as a no-show.
  final int cancellationFee;

  /// What cancelling now would cost (0 while it is free).
  final int cancelFeeNow;
  final DateTime? scheduledFor, startedAt;
  final DriverInfo? driver;
  final DeliveryInfo? delivery;

  bool get isDelivery => serviceType == 'DELIVERY';
  bool get isActive => const ['SEARCHING', 'DRIVER_ASSIGNED', 'DRIVER_ARRIVED', 'IN_PROGRESS'].contains(status);
  bool get isFinished => const ['COMPLETED', 'CANCELLED', 'NO_DRIVERS'].contains(status);
}

/// A delivery's recipient. The sender also gets the drop-off code to pass on if needed.
class DeliveryInfo {
  DeliveryInfo.fromJson(Map<String, dynamic> j)
      : recipientName = j['recipientName'] ?? '',
        recipientPhone = j['recipientPhone'],
        note = j['note'],
        dropoffPin = j['dropoffPin'];

  final String recipientName;
  final String? recipientPhone, note, dropoffPin;
}

class HistoryItem {
  HistoryItem.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        status = j['status'],
        serviceType = j['serviceType'],
        category = j['category'],
        fare = j['fare'] ?? 0,
        distanceM = j['distanceM'] ?? 0,
        durationS = j['durationS'] ?? 0,
        polyline = j['polyline'],
        requestedAt = DateTime.parse(j['requestedAt']).toLocal(),
        pickup = Place.fromJson(Map<String, dynamic>.from(j['pickup'])),
        dropoff = Place.fromJson(Map<String, dynamic>.from(j['dropoff']));

  final String id, status, serviceType, category;
  final int fare, distanceM, durationS;
  final String? polyline;
  final DateTime requestedAt;
  final Place pickup, dropoff;

  String get when => DateFormat('d MMM, HH:mm').format(requestedAt);
}

/// Straight-line distance in metres.
double distanceM(LatLng a, LatLng b) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude), dLng = rad(b.longitude - a.longitude);
  final h = math.pow(math.sin(dLat / 2), 2) + math.cos(rad(a.latitude)) * math.cos(rad(b.latitude)) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}

DateTime? _date(dynamic v) => v == null ? null : DateTime.parse(v as String).toLocal();

/// Decodes a Google encoded polyline.
List<LatLng> decodePolyline(String? encoded) {
  if (encoded == null || encoded.isEmpty) return const [];
  final points = <LatLng>[];
  var index = 0, lat = 0, lng = 0;
  while (index < encoded.length) {
    for (var i = 0; i < 2; i++) {
      var shift = 0, result = 0, b = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      // Arithmetic, not `~`: on the web `~` is unsigned 32-bit and would turn west into east.
      final delta = (result & 1) != 0 ? -((result >> 1) + 1) : (result >> 1);
      if (i == 0) {
        lat += delta;
      } else {
        lng += delta;
      }
    }
    points.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return points;
}

/// One in-trip chat message. [mine] is true for messages this passenger sent.
class ChatMessage {
  ChatMessage.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        tripId = j['tripId'],
        body = j['body'] ?? '',
        mine = j['mine'] == true,
        readAt = _date(j['readAt']),
        createdAt = _date(j['createdAt']) ?? DateTime.now();

  final String id, tripId, body;
  final bool mine;
  DateTime? readAt;
  final DateTime createdAt;
}
