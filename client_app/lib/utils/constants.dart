import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

class Constants {
  // Key lưu trữ URL trong bộ nhớ máy
  static const String _keyBaseUrl = "backend_base_url";

  // URL mặc định dùng ngrok static domain để cài IPA trên iPhone là kết nối ngay
  static const String _defaultUrl = "https://dial-siberian-parted.ngrok-free.dev";

  static String _baseUrl = _defaultUrl;

  // Lấy URL hiện tại
  static String get baseUrl => _baseUrl;

  // Lấy URL WebSocket tương ứng (đổi http -> ws và thêm /ws)
  static String get wsUrl {
    String wsBase = _baseUrl.replaceFirst('https://', 'wss://').replaceFirst('http://', 'ws://');
    return '$wsBase/ws';
  }

  // Load URL từ bộ nhớ khi khởi động App
  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyBaseUrl);
    final isMobile = !kIsWeb && (Platform.isIOS || Platform.isAndroid);
    if (saved == null || saved.trim().isEmpty) {
      _baseUrl = _defaultUrl;
    } else if (isMobile && (saved.contains('127.0.0.1') || saved.contains('localhost'))) {
      // Trên điện thoại thật, 127.0.0.1 không trỏ tới máy tính chạy backend -> tự chuyển sang ngrok
      _baseUrl = _defaultUrl;
      await prefs.setString(_keyBaseUrl, _defaultUrl);
    } else {
      _baseUrl = saved;
    }
  }

  // Cập nhật và lưu URL mới
  static Future<void> updateBaseUrl(String newUrl) async {
    if (newUrl.isEmpty) return;

    String formattedUrl = newUrl.trim();

    // Loại bỏ dấu / ở cuối nếu có
    if (formattedUrl.endsWith("/")) {
      formattedUrl = formattedUrl.substring(0, formattedUrl.length - 1);
    }

    // Đảm bảo có prefix http/https
    if (!formattedUrl.startsWith("http")) {
      formattedUrl = "https://$formattedUrl";
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyBaseUrl, formattedUrl);
    _baseUrl = formattedUrl;
  }
}
