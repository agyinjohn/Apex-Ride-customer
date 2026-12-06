import 'package:apex_ride_customer/core/models.dart';
import 'package:apex_ride_customer/widgets/recipient_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

void main() {
  test('decodes routes west of Greenwich (negative longitudes)', () {
    // Encoded by the backend for Osu -> Accra Mall.
    final pts = decodePolyline('_d|`@vqb@wwKct@');
    expect(pts, hasLength(2));
    expect(pts[0].latitude, closeTo(5.556, 1e-6));
    expect(pts[0].longitude, closeTo(-0.1822, 1e-6));
    expect(pts[1].latitude, closeTo(5.6214, 1e-6));
    expect(pts[1].longitude, closeTo(-0.1737, 1e-6));
  });

  test('empty route decodes to nothing', () {
    expect(decodePolyline(null), isEmpty);
    expect(decodePolyline(''), isEmpty);
  });

  test('cedis formats pesewas', () {
    expect(cedis(3900), 'GH₵39');
    expect(cedis(3950), 'GH₵39.50');
  });

  test('straight-line distance', () {
    expect(distanceM(const LatLng(5.556, -0.1822), const LatLng(5.6214, -0.1737)), closeTo(7330, 50));
  });

  test('trip parses reached stops, who cancelled and what is due', () {
    final t = Trip.fromJson({
      'id': 't1', 'code': 'ABC', 'status': 'CANCELLED', 'category': 'ECONOMY', 'serviceType': 'RIDE', 'paymentMethod': 'CASH',
      'pickup': {'address': 'A', 'lat': 5.5, 'lng': -0.2},
      'dropoff': {'address': 'B', 'lat': 5.6, 'lng': -0.1},
      'stops': [
        {'seq': 1, 'address': 'S1', 'lat': 5.55, 'lng': -0.15, 'reachedAt': '2026-12-06T10:00:00Z'},
        {'seq': 2, 'address': 'S2', 'lat': 5.56, 'lng': -0.14, 'reachedAt': null},
      ],
      'cancelledBy': 'ADMIN',
    });
    expect(t.reachedStops, {0});
    expect(t.cancelledBy, 'ADMIN');
    expect(t.amountDue, 0);
    expect(Trip.fromJson({...trip(), 'status': 'COMPLETED', 'paymentMethod': 'MOMO', 'amountDue': 3650}).amountDue, 3650);
  });

  test('delivery details and recipient phone check', () {
    final t = Trip.fromJson({
      ...trip(), 'serviceType': 'DELIVERY', 'category': 'MOTO_DELIVERY',
      'delivery': {'recipientName': 'Esi Mensah', 'recipientPhone': '+233244000111', 'note': 'Box', 'dropoffPin': '4821'},
    });
    expect(t.isDelivery, isTrue);
    expect(t.delivery!.dropoffPin, '4821');
    expect(Trip.fromJson(trip()).delivery, isNull);
    expect(isGhanaPhone('024 400 0111'), isTrue);
    expect(isGhanaPhone('+233 24 400 0111'), isTrue);
    expect(isGhanaPhone('0244'), isFalse);
    expect(isGhanaPhone('0744000111'), isFalse);
    expect(const Recipient(name: 'Esi', phone: '0244000111').toJson().containsKey('note'), isFalse);
  });
}

Map<String, dynamic> trip() => {
      'id': 't2', 'code': 'XYZ', 'status': 'SEARCHING', 'category': 'ECONOMY', 'serviceType': 'RIDE', 'paymentMethod': 'CASH',
      'fare': 3650, 'pickup': {'address': 'A', 'lat': 5.5, 'lng': -0.2}, 'dropoff': {'address': 'B', 'lat': 5.6, 'lng': -0.1},
    };
