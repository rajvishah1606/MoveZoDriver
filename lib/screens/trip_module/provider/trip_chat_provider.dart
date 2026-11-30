import 'dart:async';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import '../../../core/services/driver_socket_service.dart';

class TripChatProvider extends ChangeNotifier {
  TripChatProvider(this.socket, this.tripId) {
    _subscription = socket.chatEvents.listen(_event);
    join();
  }
  final DriverSocketService socket;
  final String tripId;
  StreamSubscription<Map<String, dynamic>>? _subscription;
  final List<Map<String, dynamic>> messages = [];
  final Set<String> _mine = {};
  final Map<String, String> _retryIds = {};
  final Set<String> _read = {};
  bool closed = false;
  bool sending = false;
  String? error;
  bool _disposed = false;
  dynamic get _id => int.tryParse(tripId) ?? tripId;
  bool isMine(Map<String, dynamic> m) =>
      m['senderRole'] == 'driver' ||
      m['senderType'] == 'driver' ||
      _mine.contains(m['clientMessageId']?.toString());
  Map<String, dynamic> _payload(dynamic value) {
    if (value is! Map) return {};
    final data = value['data'];
    return Map<String, dynamic>.from(data is Map ? data : value);
  }

  Future<Map<String, dynamic>> _emit(
    String event,
    Map<String, dynamic> data,
  ) async {
    final result = Completer<Map<String, dynamic>>();
    socket.emitChat(event, data, (value) {
      if (!result.isCompleted) {
        result.complete(value is Map ? Map<String, dynamic>.from(value) : {});
      }
    });
    final ack = await result.future.timeout(const Duration(seconds: 12));
    if (ack['status'] == false ||
        ack['success'] == false ||
        ack['error'] != null) {
      throw Exception(ack['message'] ?? ack['error'] ?? 'Chat request failed');
    }
    return _payload(ack);
  }

  Future<void> join() async {
    if (closed || _disposed) return;
    try {
      final data = await _emit('chat:join', {'tripId': _id});
      if (_disposed) return;
      _history(data);
      error = null;
    } on TimeoutException {
      // Messages can flow even when the server never confirms the join, so
      // this is only worth saying while nothing has arrived.
      error = messages.isEmpty ? 'chat_slow_connection'.tr() : null;
    } catch (e) {
      error = _readable(e);
    }
    _notify();
  }

  /// The server's words without Dart's "Exception: " in front.
  static String _readable(Object error) =>
      '$error'.replaceFirst(RegExp(r'^Exception:\s*'), '');

  void _history(Map<String, dynamic> data) {
    final list = data['messages'] ?? data['recentMessages'];
    if (list is List) {
      for (final item in list) {
        if (item is Map) _message(Map<String, dynamic>.from(item));
      }
    }
  }

  void _message(Map<String, dynamic> m) {
    if (m['tripId'] != null && m['tripId'].toString() != tripId) return;
    if (m['message'] is Map) m = Map<String, dynamic>.from(m['message']);
    if (m['message'] is! String && m['content'] is! String) return;
    final id = m['id'] ?? m['messageId'];
    final client = m['clientMessageId'];
    final index = messages.indexWhere(
      (other) =>
          (id != null && (other['id'] ?? other['messageId']) == id) ||
          (client != null && other['clientMessageId'] == client),
    );
    if (index < 0) {
      messages.add(m);
    } else {
      messages[index] = {...messages[index], ...m};
    }
    final fromCustomer =
        m['senderRole'] == 'customer' || m['senderType'] == 'customer';
    if (fromCustomer && id != null && _read.add(id.toString())) {
      _emit('chat:read', {'tripId': _id, 'messageId': id}).catchError((
        Object e,
      ) {
        _read.remove(id.toString());
        return <String, dynamic>{};
      });
    }
  }

  void _event(Map<String, dynamic> event) {
    final name = event['event'];
    final data = _payload(event['data']);
    if (name == 'connect') {
      join();
      return;
    }
    if (name == 'disconnect') {
      error = 'Chat disconnected. Reconnecting…';
      _notify();
      return;
    }
    final nestedMessage = data['message'];
    final eventTripId =
        data['tripId'] ??
        (nestedMessage is Map ? nestedMessage['tripId'] : null);
    if (eventTripId?.toString() != tripId) return;
    // Anything from this chat shows it is connected.
    if (name == 'chat:joined' || name == 'chat:message') error = null;
    if (name == 'chat:joined') _history(data);
    if (name == 'chat:message') _message(data);
    if (name == 'chat:read') {
      for (final m in messages) {
        if ((m['id'] ?? m['messageId']) == data['messageId']) m['read'] = true;
      }
    }
    if (name == 'chat:closed' ||
        (name == 'trip:status' &&
            [
              'completed',
              'cancelled',
              'canceled',
              'delivered',
            ].contains(data['status']))) {
      closed = true;
    }
    _notify();
  }

  Future<bool> send(String text) async {
    if (sending || closed || text.trim().isEmpty) return false;
    sending = true;
    error = null;
    _notify();
    final clientId = _retryIds.putIfAbsent(
      text.trim(),
      () => 'driver-$tripId-${DateTime.now().microsecondsSinceEpoch}',
    );
    _mine.add(clientId);
    try {
      final data = await _emit('chat:send', {
        'tripId': _id,
        'message': text.trim(),
        'clientMessageId': clientId,
      });
      if (!_disposed) _message(data);
      _retryIds.remove(text.trim());
      return true;
    } on TimeoutException {
      // The message itself may have come back without an acknowledgement.
      if (messages.any((m) => m['clientMessageId'] == clientId)) {
        _retryIds.remove(text.trim());
        return true;
      }
      error = 'chat_send_unconfirmed'.tr();
      return false;
    } catch (e) {
      error = _readable(e);
      return false;
    } finally {
      sending = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    super.dispose();
  }
}
