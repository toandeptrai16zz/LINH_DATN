import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../utils/constants.dart';
import 'credential_storage_service.dart';

typedef AuthResult = Map<String, dynamic>;

class AuthService {
  static String get baseUrl => '${Constants.baseUrl}/api/auth';

  static const Map<String, String> _headers = {
    'Content-Type': 'application/json',
    'ngrok-skip-browser-warning': 'true',
    'Bypass-Tunnel-Reminder': 'true',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
  };

  static Future<void> _saveUserSession(
    AuthResult data, {
    String? plainPassword,
    String authProvider = 'local',
    bool rememberAccount = true,
    bool? biometricEnabled,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = data['access_token']?.toString() ?? '';
    final email = data['email']?.toString() ?? '';
    final fullName = data['full_name']?.toString() ?? '';
    final avatarUrl = data['avatar_url']?.toString() ?? '';

    if (token.isNotEmpty) {
      await prefs.setString('jwt_token', token);
    }
    if (email.isNotEmpty) {
      await prefs.setString('user_email', email);
    }
    if (fullName.isNotEmpty) {
      await prefs.setString('user_name', fullName);
    }
    if (avatarUrl.isNotEmpty) {
      await prefs.setString('user_avatar', avatarUrl);
    } else {
      await prefs.remove('user_avatar');
    }
    await prefs.setString('auth_provider', authProvider);

    if (data.containsKey('needs_password')) {
      await prefs.setBool('needs_password', data['needs_password'] == true);
    } else if (plainPassword != null && plainPassword.isNotEmpty) {
      await prefs.setBool('needs_password', false);
    }

    if (rememberAccount && email.isNotEmpty) {
      await CredentialStorageService.saveOrUpdateAccount(
        email: email,
        fullName: fullName,
        avatarUrl: avatarUrl,
        password: plainPassword,
        accessToken: token,
        authProvider: authProvider,
        biometricEnabled: biometricEnabled,
      );
    }
  }

  static Future<AuthResult> setPassword(
    String email,
    String newPassword, {
    bool enableBiometric = true,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? '';
      final response = await http
          .post(
            Uri.parse('$baseUrl/set-password'),
            headers: {
              ..._headers,
              if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'email': email, 'new_password': newPassword}),
          )
          .timeout(const Duration(seconds: 12));
      final data = jsonDecode(utf8.decode(response.bodyBytes)) as AuthResult;
      if (response.statusCode == 200) {
        await prefs.setBool('needs_password', false);
        await CredentialStorageService.updatePasswordForEmail(
          email,
          newPassword,
          biometricEnabled: enableBiometric,
        );
        return {'success': true, 'message': data['message']};
      }
      return {'success': false, 'message': data['detail'] ?? 'Lỗi đặt mật khẩu'};
    } catch (e) {
      return {'success': false, 'message': 'Không thể kết nối máy chủ: $e'};
    }
  }

  static String _generateSessionId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final rand = Random.secure();
    final suffix = List.generate(24, (_) => chars[rand.nextInt(chars.length)]).join();
    return 'sess_${DateTime.now().millisecondsSinceEpoch}_$suffix';
  }

  static Future<AuthResult> sendOtp(String email) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/send-otp'),
            headers: _headers,
            body: jsonEncode({'email': email}),
          )
          .timeout(const Duration(seconds: 12));
      final data = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200) {
        return {'success': true, 'message': data['message']};
      } else {
        return {'success': false, 'message': data['detail'] ?? 'Lỗi gửi OTP'};
      }
    } catch (e) {
      return {'success': false, 'message': 'Không thể kết nối đến máy chủ: $e'};
    }
  }

  static Future<AuthResult> register(
    String email,
    String fullName,
    String password,
    String otpCode,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/register'),
            headers: _headers,
            body: jsonEncode({
              'email': email,
              'full_name': fullName,
              'password': password,
              'otp_code': otpCode,
            }),
          )
          .timeout(const Duration(seconds: 12));
      final data = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200) {
        await _saveUserSession(
          data,
          plainPassword: password,
          authProvider: 'local',
          rememberAccount: true,
          biometricEnabled: true,
        );
        return {'success': true, 'message': data['message']};
      } else {
        return {'success': false, 'message': data['detail'] ?? 'Lỗi đăng ký'};
      }
    } catch (e) {
      return {'success': false, 'message': 'Lỗi rớt mạng: $e'};
    }
  }

  static Future<AuthResult> login(
    String email,
    String password, {
    bool rememberAccount = true,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/login'),
            headers: _headers,
            body: jsonEncode({
              'email': email,
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 12));
      final data = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200) {
        final existing = await CredentialStorageService.getAccountByEmail(email);
        await _saveUserSession(
          data,
          plainPassword: password,
          authProvider: existing?.authProvider ?? 'local',
          rememberAccount: rememberAccount,
          biometricEnabled: existing?.biometricEnabled ?? true,
        );
        return {
          'success': true,
          'message': 'Đăng nhập thành công',
          'token': data['access_token'],
        };
      } else {
        return {
          'success': false,
          'message': data['detail'] ?? 'Sai email hoặc mật khẩu',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'Không thể kết nối máy chủ: $e'};
    }
  }

  static Future<AuthResult> loginWithGoogle({
    bool Function()? isCancelled,
  }) async {
    final sessionId = _generateSessionId();
    final loginUri = Uri.parse('$baseUrl/google/login?session_id=$sessionId');
    final useInAppBrowser = !kIsWeb && (Platform.isIOS || Platform.isAndroid);

    try {
      final launched = await launchUrl(
        loginUri,
        mode: useInAppBrowser
            ? LaunchMode.inAppBrowserView
            : LaunchMode.externalApplication,
      );
      if (!launched) {
        return {
          'success': false,
          'message': 'Không mở được trình duyệt để đăng nhập Google.',
        };
      }

      Future<void> dismissBrowserIfNeeded() async {
        if (useInAppBrowser) {
          try {
            await closeInAppWebView();
          } catch (_) {}
        }
      }

      for (int i = 0; i < 120; i++) {
        await Future.delayed(const Duration(milliseconds: 1000));

        if (isCancelled != null && isCancelled()) {
          await dismissBrowserIfNeeded();
          return {
            'success': false,
            'cancelled': true,
            'message': 'Đã hủy đăng nhập Google',
          };
        }

        try {
          final res = await http
              .get(
                Uri.parse('$baseUrl/google/status/$sessionId'),
                headers: _headers,
              )
              .timeout(const Duration(seconds: 6));

          if (res.statusCode == 200) {
            final data = jsonDecode(res.body) as Map<String, dynamic>;
            final status = data['status'];

            if (status == 'completed') {
              await _saveUserSession(
                data,
                authProvider: 'google',
                rememberAccount: true,
                biometricEnabled: true,
              );
              await dismissBrowserIfNeeded();
              return {
                'success': true,
                'message': 'Chào mừng ${data['full_name'] ?? 'bạn'}!',
                'token': data['access_token'],
                'email': data['email'],
                'needs_password': data['needs_password'] == true,
              };
            } else if (status == 'failed') {
              await dismissBrowserIfNeeded();
              return {
                'success': false,
                'message': data['detail'] ?? 'Đăng nhập Google thất bại',
              };
            } else if (status == 'expired') {
              await dismissBrowserIfNeeded();
              return {
                'success': false,
                'message': 'Phiên đăng nhập Google đã hết hạn, vui lòng thử lại.',
              };
            }
          }
        } catch (_) {}
      }

      await dismissBrowserIfNeeded();
      return {
        'success': false,
        'message': 'Hết thời gian chờ đăng nhập Google.',
      };
    } catch (e) {
      return {'success': false, 'message': 'Lỗi khởi tạo Google Login: $e'};
    }
  }

  /// Đăng nhập nhanh từ tài khoản đã lưu (dùng cho 1 chạm / Face ID / Gmail đã nhớ)
  static Future<AuthResult> quickLoginWithSavedAccount(SavedAccount account) async {
    // 1. Ưu tiên đăng nhập bằng mật khẩu đã lưu (nếu có)
    if (account.hasPassword) {
      final pwRes = await login(
        account.email,
        account.password!,
        rememberAccount: true,
      );
      if (pwRes['success'] == true) {
        return {
          ...pwRes,
          'message': 'Đăng nhập nhanh thành công (${account.email})',
        };
      }
    }

    // 2. Nếu chưa đặt mật khẩu (hoặc tài khoản Google mới) -> xác thực lại bằng token phiên đã lưu
    if (account.accessToken != null && account.accessToken!.isNotEmpty) {
      try {
        final response = await http
            .post(
              Uri.parse('$baseUrl/session-login'),
              headers: _headers,
              body: jsonEncode({'access_token': account.accessToken}),
            )
            .timeout(const Duration(seconds: 10));
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode == 200) {
          await _saveUserSession(
            data,
            plainPassword: account.password,
            authProvider: account.authProvider,
            rememberAccount: true,
            biometricEnabled: account.biometricEnabled,
          );
          return {
            'success': true,
            'message': 'Chào mừng trở lại ${data['full_name'] ?? account.fullName}!',
            'token': data['access_token'],
          };
        }
        return {
          'success': false,
          'requiresReauth': true,
          'message': data['detail'] ?? 'Phiên đã hết hạn, vui lòng đăng nhập lại.',
        };
      } catch (e) {
        return {'success': false, 'message': 'Không thể kết nối máy chủ: $e'};
      }
    }

    return {
      'success': false,
      'requiresReauth': true,
      'message': 'Tài khoản chưa có mật khẩu hoặc phiên hợp lệ. Vui lòng đăng nhập lại.',
    };
  }

  /// Đăng xuất phiên hiện tại nhưng VẪN GIỮ danh sách tài khoản đã ghi nhớ cho lần sau
  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jwt_token');
    await prefs.remove('user_email');
    await prefs.remove('user_name');
    await prefs.remove('user_avatar');
    await prefs.remove('needs_password');
    await prefs.remove('auth_provider');
  }

  static Future<AuthResult> sendForgotPasswordOtp(String email) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/forgot-password/send-otp'),
            headers: _headers,
            body: jsonEncode({'email': email.trim()}),
          )
          .timeout(const Duration(seconds: 12));
      final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return {'success': true, 'message': data['message']};
      }
      return {'success': false, 'message': data['detail'] ?? 'Không thể gửi mã OTP'};
    } catch (e) {
      return {'success': false, 'message': 'Không thể kết nối máy chủ: $e'};
    }
  }

  static Future<AuthResult> resetPasswordWithOtp(
    String email,
    String otpCode,
    String newPassword,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/forgot-password/reset'),
            headers: _headers,
            body: jsonEncode({
              'email': email.trim(),
              'otp_code': otpCode.trim(),
              'new_password': newPassword.trim(),
            }),
          )
          .timeout(const Duration(seconds: 12));
      final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        await CredentialStorageService.updatePasswordForEmail(
          email.trim(),
          newPassword.trim(),
        );
        return {'success': true, 'message': data['message']};
      }
      return {'success': false, 'message': data['detail'] ?? 'Không thể đặt lại mật khẩu'};
    } catch (e) {
      return {'success': false, 'message': 'Không thể kết nối máy chủ: $e'};
    }
  }

  static Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token') != null;
  }
}
