import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import 'config.dart';

/// Socket.IO connection to the API. Exposes trip updates and live driver positions as streams.
class Realtime {
  io.Socket? _socket;
  final _tripUpdates = StreamController<Map<String, dynamic>>.broadcast();
  final _driverLocations = StreamController<Map<String, dynamic>>.broadcast();
  final _walletUpdates = StreamController<Map<String, dynamic>>.broadcast();
  final _chat = StreamController<Map<String, dynamic>>.broadcast();
  final _chatReads = StreamController<Map<String, dynamic>>.broadcast();

  /// A chat message on a trip (from either side): see [ChatMessage].
  Stream<Map<String, dynamic>> get chatMessages => _chat.stream;

  /// The driver read messages: `{tripId, ids}`.
  Stream<Map<String, dynamic>> get chatReads => _chatReads.stream;

  Stream<Map<String, dynamic>> get tripUpdates => _tripUpdates.stream;
  Stream<Map<String, dynamic>> get driverLocations => _driverLocations.stream;

  /// A payment was credited: `{reference, amount, balance}`.
  Stream<Map<String, dynamic>> get walletUpdates => _walletUpdates.stream;

  void connect(String token) {
    disconnect();
    final s = io.io(
      AppConfig.apiUrl,
      io.OptionBuilder().setTransports(['websocket']).setAuth({'token': token}).enableReconnection().disableAutoConnect().build(),
    );
    s.on('trip:updated', (d) => _tripUpdates.add(Map<String, dynamic>.from(d as Map)));
    s.on('wallet:updated', (d) => _walletUpdates.add(Map<String, dynamic>.from(d as Map)));
    s.on('trip:message', (d) => _chat.add(Map<String, dynamic>.from(d as Map)));
    s.on('trip:messages_read', (d) => _chatReads.add(Map<String, dynamic>.from(d as Map)));
    s.on('trip:driver_location', (d) => _driverLocations.add(Map<String, dynamic>.from(d as Map)));
    s.connect();
    _socket = s;
  }

  void disconnect() {
    _socket?.dispose();
    _socket = null;
  }
}
