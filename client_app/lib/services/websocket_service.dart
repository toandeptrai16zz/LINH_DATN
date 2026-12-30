import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/io.dart';
import '../utils/constants.dart';

/// Singleton WebSocket service - push realtime từ Backend → Flutter
class WebSocketService {
  static final WebSocketService _instance = WebSocketService._internal();
  factory WebSocketService() => _instance;
  WebSocketService._internal();

  WebSocketChannel? _channel;
  final _controller = StreamController<Map<String, dynamic>>.broadcast();
  Timer? _reconnectTimer;
  bool _isConnected = false;
  bool _disposed = false;

  Stream<Map<String, dynamic>> get stream => _controller.stream;
  bool get isConnected => _isConnected;

  String get _wsUrl => Constants.wsUrl;

  Future<void> connect({bool forceReconnect = false}) async {
    if (_disposed) return;
    if (forceReconnect) {
      _reconnectTimer?.cancel();
      try {
        await _channel?.sink.close();
      } catch (_) {}
      _channel = null;
      _isConnected = false;
    }
    if (_isConnected) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? '';
      final rawUri = Uri.parse(_wsUrl);
      final uri = token.isNotEmpty
          ? rawUri.replace(queryParameters: {...rawUri.queryParameters, 'token': token})
          : rawUri;

      _channel = kIsWeb
          ? WebSocketChannel.connect(uri)
          : IOWebSocketChannel.connect(
              uri,
              headers: {
                "Bypass-Tunnel-Reminder": "true",
                "ngrok-skip-browser-warning": "true",
              },
            );

      print('🔌 WebSocket Attempting to connect to $_wsUrl...');
      _isConnected = true;

      _channel!.stream.listen(
        (data) {
          try {
            final json = jsonDecode(data as String) as Map<String, dynamic>;
            if (json['type'] != 'pong') {
              _controller.add(json);
            }
          } catch (e) {
            print('❌ Lỗi parse WebSocket data: $e');
          }
        },
        onDone: () {
          print('🔌 WebSocket disconnected');
          _isConnected = false;
          _scheduleReconnect();
        },
        onError: (e) {
          print('❌ WebSocket error: $e');
          _isConnected = false;
          _scheduleReconnect();
        },
        cancelOnError: true,
      );

      Timer.periodic(const Duration(seconds: 20), (t) {
        if (_disposed || !_isConnected) {
          t.cancel();
          return;
        }
        try {
          _channel?.sink.add(jsonEncode({'type': 'ping'}));
        } catch (_) {}
      });
    } catch (e) {
      print('❌ Không thể kết nối WebSocket: $e');
      _isConnected = false;
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (_disposed) return;
      try {
        _channel?.sink.close();
        _channel = null;
        _isConnected = false;
        connect();
      } catch (_) {
        _scheduleReconnect();
      }
    });
  }

  void disconnect() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _channel?.sink.close();
    _controller.close();
  }
}
