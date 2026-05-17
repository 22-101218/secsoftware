import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../config.dart';

class SocketService {
  static final SocketService instance = SocketService._();
  SocketService._();

  io.Socket? _socket;
  bool _connected = false;
  List<String> _lastOnline = const [];

  final _messageCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final _onlineCtrl = StreamController<List<String>>.broadcast();
  final _typingCtrl = StreamController<String>.broadcast();
  final _stopTypingCtrl = StreamController<String>.broadcast();
  final _readCtrl = StreamController<String>.broadcast();
  final _connectionCtrl = StreamController<bool>.broadcast();

  Stream<Map<String, dynamic>> get onMessage => _messageCtrl.stream;
  Stream<List<String>> get onOnlineUsers => _onlineCtrl.stream;
  Stream<String> get onTyping => _typingCtrl.stream;
  Stream<String> get onStopTyping => _stopTypingCtrl.stream;
  Stream<String> get onRead => _readCtrl.stream;
  Stream<bool> get onConnectionChange => _connectionCtrl.stream;

  bool get isConnected => _connected;
  List<String> get currentOnlineUsers => _lastOnline;

  void connect(String token) {
    // Disconnect any prior socket cleanly
    _socket?.dispose();

    _socket = io.io(
      socketBase,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableAutoConnect()
          .enableReconnection()
          .setReconnectionAttempts(999)
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(5000)
          .setAuth({'token': token})
          .build(),
    );

    _socket!.onConnect((_) {
      _connected = true;
      _connectionCtrl.add(true);
      // Re-broadcast last-known online users so any new subscribers catch up
      if (_lastOnline.isNotEmpty) _onlineCtrl.add(_lastOnline);
      // ignore: avoid_print
      print('[socket] connected (${_socket?.id})');
    });

    _socket!.onDisconnect((_) {
      _connected = false;
      _connectionCtrl.add(false);
      // ignore: avoid_print
      print('[socket] disconnected');
    });

    _socket!.onConnectError((e) {
      // ignore: avoid_print
      print('[socket] connect_error: $e');
    });
    _socket!.onError((e) {
      // ignore: avoid_print
      print('[socket] error: $e');
    });

    _socket!.on('receive-message', (data) {
      if (data is Map) _messageCtrl.add(Map<String, dynamic>.from(data));
    });

    _socket!.on('online-users', (data) {
      if (data is List) {
        _lastOnline = List<String>.from(data);
        _onlineCtrl.add(_lastOnline);
      }
    });

    _socket!.on('user-typing', (data) {
      final id = data is Map ? data['userId']?.toString() : data?.toString();
      if (id != null) _typingCtrl.add(id);
    });
    _socket!.on('user-stop-typing', (data) {
      final id = data is Map ? data['userId']?.toString() : data?.toString();
      if (id != null) _stopTypingCtrl.add(id);
    });
    _socket!.on('messages-read', (data) {
      final id = data is Map ? data['readBy']?.toString() : data?.toString();
      if (id != null) _readCtrl.add(id);
    });
  }

  void disconnect() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _connected = false;
    _lastOnline = const [];
  }

  void emit(String event, dynamic data) => _socket?.emit(event, data);

  void sendMessage(Map<String, dynamic> payload) => emit('notify-message', payload);
  void joinGroup(String groupId) => emit('join-group', groupId);
  void startTyping(String toUserId, {String? groupId}) =>
    groupId != null
      ? emit('typing', {'groupId': groupId})
      : emit('typing', toUserId);

  void stopTyping(String toUserId, {String? groupId}) =>
    groupId != null
      ? emit('stop-typing', {'groupId': groupId})
      : emit('stop-typing', toUserId);
  void markRead(String fromUserId) => emit('mark-read', {'senderId': fromUserId});
}
