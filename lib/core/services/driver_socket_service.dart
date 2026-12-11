import '../utils/app_log.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../constants/api_endpoints.dart';
import 'shared_preferences.dart';

typedef SocketEventHandler = void Function(Map<String, dynamic> data);

class DriverSocketService {
  io.Socket? _socket;
  final _chatEvents = StreamController<Map<String, dynamic>>.broadcast();
  final _shiftingEvents = StreamController<Map<String, dynamic>>.broadcast();
  final _deliveryOtpEvents = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get deliveryOtpEvents =>
      _deliveryOtpEvents.stream;
  final _flexEvents = StreamController<Map<String, dynamic>>.broadcast();

  /// Every server event, for notifications. Delivered at once, before the
  /// handlers below act on it.
  final _appEvents =
      StreamController<({String event, Map<String, dynamic> data})>.broadcast(
        sync: true,
      );
  Stream<({String event, Map<String, dynamic> data})> get appEvents =>
      _appEvents.stream;

  /// Flex 15 realtime events (`flex.*`), as `{event, data}`.
  Stream<Map<String, dynamic>> get flexEvents => _flexEvents.stream;
  Stream<Map<String, dynamic>> get shiftingEvents => _shiftingEvents.stream;
  Stream<Map<String, dynamic>> get chatEvents => _chatEvents.stream;

  void emitChat(
    String event,
    Map<String, dynamic> payload,
    void Function(dynamic) ack,
  ) {
    if (!isConnected) {
      ack({
        'status': false,
        'message': 'Chat is disconnected. Please reconnect.',
      });
      return;
    }
    _socket!.emitWithAck(
      event,
      payload,
      ack: (response) {
        ack(response);
      },
    );
  }

  bool get isConnected => _socket?.connected == true;

  Future<void> connect({
    required VoidCallback onConnected,
    required VoidCallback onDisconnected,
    required SocketEventHandler onPong,
    required SocketEventHandler onBookingStatus,
    required SocketEventHandler onTripStatus,
    required SocketEventHandler onLoadOffer,
    required SocketEventHandler onLoadAccepted,
    required SocketEventHandler onLoadUnavailable,
    required SocketEventHandler onLoadCancelled,
    required SocketEventHandler onError,
  }) async {
    final token = (await AppPreferences.getAccessToken())?.trim() ?? '';
    if (token.isEmpty) {
      onError({'message': 'Access token not found'});
      return;
    }
    disconnect();
    final socket = io.io(
      '${ApiEndpoints.socketBaseUrl}/driver',
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setExtraHeaders({'Authorization': 'Bearer $token'})
          .setAuth({'token': token})
          .disableAutoConnect()
          .enableForceNew()
          .enableReconnection()
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(5000)
          .build(),
    );
    _socket = socket;
    socket.onAny((event, data) {
      AppLog.socket('event $event: $data');
      _appEvents.add((event: event, data: _eventData(data)));
    });
    socket.onConnect((_) {
      AppLog.socket('connected');
      onConnected();
      _shiftingEvents.add({'event': 'connect', 'data': <String, dynamic>{}});
      _chatEvents.add({'event': 'connect', 'data': <String, dynamic>{}});
      socket.emit('ping', <String, dynamic>{});
    });
    socket.onDisconnect((reason) {
      AppLog.socket('disconnected: $reason');
      onDisconnected();
      _chatEvents.add({'event': 'disconnect', 'data': <String, dynamic>{}});
    });
    socket.onConnectError((error) {
      AppLog.socket('connect error: $error');
      onError(_asPayload(error));
    });
    socket.onError((error) {
      AppLog.socket('error: $error');
      onError(_asPayload(error));
    });
    socket.on('pong', (value) => onPong(_eventData(value)));
    for (final event in [
      'chat:joined',
      'chat:message',
      'chat:read',
      'chat:closed',
      'trip:status',
    ]) {
      socket.on(
        event,
        (value) => _chatEvents.add({'event': event, 'data': _eventData(value)}),
      );
    }
    socket.on('booking:status', (value) => onBookingStatus(_eventData(value)));
    socket.on('trip:status', (value) => onTripStatus(_eventData(value)));
    socket.on(
      'delivery:otp',
      (value) => _deliveryOtpEvents.add(_eventData(value)),
    );
    socket.on('load:offer', (value) => onLoadOffer(_eventData(value)));
    socket.on('load:new', (value) => onLoadOffer(_eventData(value)));
    socket.on('load:accepted', (value) => onLoadAccepted(_eventData(value)));
    // A bid the customer accepted: the same payload (type, scheduledAt).
    socket.on('bid:accepted', (value) => onLoadAccepted(_eventData(value)));
    socket.on(
      'load:unavailable',
      (value) => onLoadUnavailable(_eventData(value)),
    );
    socket.on('load:cancelled', (value) => onLoadCancelled(_eventData(value)));
    for (final event in const [
      'home-shifting:request',
      'home-shifting:accepted',
      'home-shifting:unavailable',
      'home-shifting:cancelled',
      'home-shifting:status',
      'shifting:request',
      'shifting:unavailable',
      'shifting:accepted',
      'shifting:cancelled',
      'shifting:status',
    ]) {
      socket.on(
        event,
        (value) =>
            _shiftingEvents.add({'event': event, 'data': _eventData(value)}),
      );
    }
    for (final event in const [
      'flex.job_offer',
      'flex.hold_started',
      'flex.hold_tick',
      'flex.order_added',
      'flex.matched',
      'flex.window_expired',
      'flex.send_now',
      'flex.zone_warning',
      'flex.strike',
      'flex.pair_changed',
    ]) {
      socket.on(
        event,
        (value) => _flexEvents.add({'event': event, 'data': _eventData(value)}),
      );
    }
    // After a reconnect the REST state is the source of truth.
    socket.onConnect((_) => _flexEvents.add({'event': 'connect', 'data': {}}));
    socket.connect();
  }

  void ping() => _socket?.emit('ping', <String, dynamic>{});

  void disconnect() {
    final socket = _socket;
    if (socket == null) return;
    socket.clearListeners();
    socket.disconnect();
    socket.dispose();
    _socket = null;
  }

  Map<String, dynamic> _eventData(dynamic value) {
    final payload = _asPayload(value);
    final data = payload['data'];
    return data is Map ? Map<String, dynamic>.from(data) : payload;
  }

  Map<String, dynamic> _asPayload(dynamic value) {
    if (value is Map) {
      final payload = Map<String, dynamic>.from(value);
      // Server errors arrive as {"error": {"code": ..., "message": ...}}.
      final error = payload['error'];
      if (payload['message'] == null && error is Map) {
        payload['message'] = error['message'];
        payload['code'] ??= error['code'];
      }
      return payload;
    }
    if (value is List && value.isNotEmpty) {
      return _asPayload(value.first);
    }
    return {'message': value?.toString() ?? 'Socket error'};
  }
}
