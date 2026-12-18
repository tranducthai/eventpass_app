import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import 'auth.dart';
import 'config.dart';
import 'query.dart';

/// Live unread count: one connection per signed-in session, opened and closed with it.
final notificationSocket = NotificationSocket();

class NotificationSocket {
  io.Socket? _socket;
  String? _userId;

  void start() {
    auth.addListener(_sync);
    _sync();
  }

  void _sync() {
    if (auth.userId == _userId) return;
    _socket?.dispose();
    _socket = null;
    _userId = auth.userId;
    if (_userId == null) return;
    final socket = io.io(
      '${Config.notificationWs}/notifications',
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableForceNew()
          .disableAutoConnect()
          // A callback: a reconnect sends the current token, not the one from the first connection.
          .setAuthFn((cb) => cb({'token': auth.accessToken}))
          .build(),
    );
    socket.on('notification', (_) {
      queries.update<int>('notifications/unread', (n) => (n ?? 0) + 1);
      queries.invalidate('notifications/list');
    });
    socket.connect();
    _socket = socket;
  }
}

/// Live seat colours: writes every `seat:update` of the event straight into the cached seat state.
class SeatMapSocket {
  final String eventId;

  /// The screen polls slowly while this is true, and fast again if the socket drops.
  final connected = ValueNotifier(false);
  late final io.Socket _socket;

  SeatMapSocket(this.eventId) {
    final key = 'seat-state/$eventId';
    _socket = io.io(
      '${Config.eventWs}/seat-map',
      io.OptionBuilder().setTransports(['websocket']).enableForceNew().disableAutoConnect().build(),
    );
    _socket.onConnect((_) {
      _socket.emit('subscribe', eventId);
      connected.value = true;
      queries.invalidate(key); // whatever changed while not subscribed
    });
    _socket.onDisconnect((_) => connected.value = false);
    _socket.on('seat:update', (data) {
      if (data is! Map) return;
      queries.update<Map<String, String>>(key, (old) => {...?old, '${data['id']}': '${data['status']}'});
    });
    _socket.connect();
  }

  void dispose() {
    // dispose() also removes the listeners, so nothing touches `connected` afterwards.
    _socket.emit('unsubscribe', eventId);
    _socket.dispose();
    connected.dispose();
  }
}
