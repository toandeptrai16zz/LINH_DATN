import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/constants.dart';

class ApiService {
  static final _defaultHeaders = {
    "Bypass-Tunnel-Reminder": "true",
    "ngrok-skip-browser-warning": "true",
    "User-Agent":
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
  };

  static Future<Map<String, String>> _authHeaders({bool json = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token') ?? '';
    return {
      ..._defaultHeaders,
      if (json) "Content-Type": "application/json; charset=UTF-8",
      if (token.isNotEmpty) "Authorization": "Bearer $token",
    };
  }

  static String _extractError(http.Response response, String fallback) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map && decoded['detail'] != null) {
        return decoded['detail'].toString();
      }
      if (decoded is Map && decoded['message'] != null) {
        return decoded['message'].toString();
      }
    } catch (_) {}
    return fallback;
  }

  // === DYNAMIC DEVICE REGISTRY ===

  static Future<List<Map<String, dynamic>>> getAvailablePins() async {
    try {
      final response = await http
          .get(
            Uri.parse('${Constants.baseUrl}/devices/available-pins'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final list = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
        return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      print("❌ Lỗi lấy danh sách pin: $e");
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> getAllDevices() async {
    try {
      final url = '${Constants.baseUrl}/devices';
      final response = await http
          .get(Uri.parse(url), headers: await _authHeaders())
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final list = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
        return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      print("❌ Lỗi lấy danh sách thiết bị: $e");
    }
    return [];
  }

  static Future<bool> createDevice(Map<String, dynamic> data) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/devices'),
            headers: await _authHeaders(json: true),
            body: jsonEncode(data),
          )
          .timeout(const Duration(seconds: 15));
      return response.statusCode == 200;
    } catch (e) {
      print("❌ Lỗi tạo thiết bị: $e");
      return false;
    }
  }

  static Future<Map<String, dynamic>> deleteDeviceDetailed(String deviceId) async {
    try {
      final response = await http
          .delete(
            Uri.parse('${Constants.baseUrl}/devices/$deviceId'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return {"success": true, "message": "Đã xóa thiết bị"};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể xóa thiết bị"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối: $e"};
    }
  }

  static Future<bool> deleteDevice(String deviceId) async {
    final res = await deleteDeviceDetailed(deviceId);
    return res['success'] == true;
  }

  static Future<Map<String, dynamic>> updateDeviceDetailed(
    String deviceId,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await http
          .put(
            Uri.parse('${Constants.baseUrl}/devices/$deviceId'),
            headers: await _authHeaders(json: true),
            body: jsonEncode(data),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "message": body['message'] ?? "Cập nhật thành công", "data": body['data']};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể cập nhật thiết bị"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối: $e"};
    }
  }

  static Future<bool> updateDevice(String deviceId, Map<String, dynamic> data) async {
    final res = await updateDeviceDetailed(deviceId, data);
    return res['success'] == true;
  }

  // === DEVICE CONTROL (ON/OFF & AC/IR) ===

  static Future<Map<String, dynamic>> toggleDeviceDetailed(
    String deviceId,
    bool status,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/device/update'),
            headers: await _authHeaders(json: true),
            body: jsonEncode({"device_id": deviceId, "status": status}),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "data": body['data']};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể gửi lệnh điều khiển!"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối Server: $e"};
    }
  }

  static Future<bool> toggleDevice(String deviceId, bool status) async {
    final res = await toggleDeviceDetailed(deviceId, status);
    return res['success'] == true;
  }

  /// Điều khiển chi tiết Điều hòa (nhiệt độ 16-30°C, chế độ, quạt, đảo gió & IR Node)
  static Future<Map<String, dynamic>> controlAc(
    String deviceId, {
    bool? status,
    int? temperature,
    String? acMode,
    String? fanSpeed,
    bool? swing,
    String? irProtocol,
    String? irNodeId,
    bool? irEnabled,
  }) async {
    try {
      final payload = <String, dynamic>{
        if (status != null) "status": status,
        if (temperature != null) "temperature": temperature,
        if (acMode != null) "ac_mode": acMode,
        if (fanSpeed != null) "fan_speed": fanSpeed,
        if (swing != null) "swing": swing,
        if (irProtocol != null) "ir_protocol": irProtocol,
        if (irNodeId != null) "ir_node_id": irNodeId,
        if (irEnabled != null) "ir_enabled": irEnabled,
      };
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/devices/$deviceId/ac'),
            headers: await _authHeaders(json: true),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {
          "success": true,
          "message": body['message'] ?? "Đã cập nhật điều hòa",
          "data": body['data'],
          "mqtt_payload": body['mqtt_payload'],
        };
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể điều khiển điều hòa"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối Server: $e"};
    }
  }

  static Future<List<String>> getIrProtocols() async {
    try {
      final response = await http
          .get(
            Uri.parse('${Constants.baseUrl}/devices/ir/protocols'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        final list = body['protocols'] as List<dynamic>? ?? [];
        return list.map((e) => e.toString()).toList();
      }
    } catch (_) {}
    return [
      "DAIKIN",
      "PANASONIC",
      "LG",
      "SAMSUNG",
      "MITSUBISHI",
      "GREE",
      "CASPER",
      "COOLIX",
      "TOSHIBA",
      "SHARP",
      "NEC",
    ];
  }

  static Future<Map<String, dynamic>> triggerRelayTest(
    String mode, {
    int speedMs = 130,
    int durationS = 15,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/devices/relay-test'),
            headers: await _authHeaders(json: true),
            body: jsonEncode({
              "mode": mode,
              "speed_ms": speedMs,
              "duration_s": durationS,
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "message": body['message'] ?? "OK"};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không gửi được lệnh Test Relay"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối: $e"};
    }
  }

  // === QUẢN LÝ THÀNH VIÊN CẢ NHÀ (HOME MEMBERS) ===

  static Future<Map<String, dynamic>?> getHomeMembers() async {
    try {
      final response = await http
          .get(
            Uri.parse('${Constants.baseUrl}/home/members'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      }
    } catch (e) {
      print("❌ Lỗi lấy danh sách thành viên nhà: $e");
    }
    return null;
  }

  static Future<Map<String, dynamic>> addHomeMember(
    String email,
    String role, {
    bool instant = true,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/home/members'),
            headers: await _authHeaders(json: true),
            body: jsonEncode({"email": email, "role": role, "instant": instant}),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "message": body['message'] ?? "Đã thêm thành viên!"};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể thêm thành viên"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối Server: $e"};
    }
  }

  static Future<Map<String, dynamic>> updateHomeMemberRole(
    String memberEmail,
    String role,
  ) async {
    try {
      final encodedEmail = Uri.encodeComponent(memberEmail);
      final response = await http
          .put(
            Uri.parse('${Constants.baseUrl}/home/members/$encodedEmail'),
            headers: await _authHeaders(json: true),
            body: jsonEncode({"role": role}),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "message": body['message'] ?? "Đã cập nhật quyền"};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể cập nhật quyền"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối: $e"};
    }
  }

  static Future<Map<String, dynamic>> removeHomeMember(String memberEmail) async {
    try {
      final encodedEmail = Uri.encodeComponent(memberEmail);
      final response = await http
          .delete(
            Uri.parse('${Constants.baseUrl}/home/members/$encodedEmail'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "message": body['message'] ?? "Đã xóa thành viên"};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể xóa thành viên"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối: $e"};
    }
  }

  // === CHIA SẺ THIẾT BỊ QUA GMAIL ===

  static Future<Map<String, dynamic>?> getDeviceShares(String deviceId) async {
    try {
      final response = await http
          .get(
            Uri.parse('${Constants.baseUrl}/devices/$deviceId/shares'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      }
    } catch (e) {
      print("❌ Lỗi lấy danh sách chia sẻ: $e");
    }
    return null;
  }

  static Future<Map<String, dynamic>> inviteDeviceShare(
    String deviceId,
    String email,
    String role,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/devices/$deviceId/shares'),
            headers: await _authHeaders(json: true),
            body: jsonEncode({"email": email, "role": role}),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "message": body['message'] ?? "Đã gửi lời mời!"};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể gửi lời mời chia sẻ"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối Server: $e"};
    }
  }

  static Future<Map<String, dynamic>> updateDeviceShareRole(
    String deviceId,
    String memberEmail,
    String role,
  ) async {
    try {
      final encodedEmail = Uri.encodeComponent(memberEmail);
      final response = await http
          .put(
            Uri.parse('${Constants.baseUrl}/devices/$deviceId/shares/$encodedEmail'),
            headers: await _authHeaders(json: true),
            body: jsonEncode({"role": role}),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "message": body['message'] ?? "Đã cập nhật quyền hạn"};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể cập nhật quyền hạn"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối: $e"};
    }
  }

  static Future<Map<String, dynamic>> resendDeviceShareInvite(
    String deviceId,
    String memberEmail,
  ) async {
    try {
      final encodedEmail = Uri.encodeComponent(memberEmail);
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/devices/$deviceId/shares/$encodedEmail/resend'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "message": body['message'] ?? "Đã gửi lại email mời"};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể gửi lại email"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối: $e"};
    }
  }

  static Future<Map<String, dynamic>> revokeDeviceShare(
    String deviceId,
    String memberEmail,
  ) async {
    try {
      final encodedEmail = Uri.encodeComponent(memberEmail);
      final response = await http
          .delete(
            Uri.parse('${Constants.baseUrl}/devices/$deviceId/shares/$encodedEmail'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "message": body['message'] ?? "Đã thu hồi quyền truy cập"};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể thu hồi quyền truy cập"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối: $e"};
    }
  }

  static Future<List<Map<String, dynamic>>> getPendingShareInvites() async {
    try {
      final response = await http
          .get(
            Uri.parse('${Constants.baseUrl}/devices/shares/pending'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        final list = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
        return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<Map<String, dynamic>> respondToShareInvite(
    String shareId,
    bool accept,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/devices/shares/$shareId/respond'),
            headers: await _authHeaders(json: true),
            body: jsonEncode({"accept": accept}),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "message": body['message'] ?? "Thành công"};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể xử lý lời mời"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối: $e"};
    }
  }

  // === NHẬT KÝ HOẠT ĐỘNG & NGỮ CẢNH 1 CHẠM ===

  static Future<List<Map<String, dynamic>>> getDeviceLogs({
    String? deviceId,
    int limit = 50,
  }) async {
    try {
      final q = deviceId != null && deviceId.isNotEmpty
          ? '?device_id=${Uri.encodeComponent(deviceId)}&limit=$limit'
          : '?limit=$limit';
      final response = await http
          .get(
            Uri.parse('${Constants.baseUrl}/devices/logs$q'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final list = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
        return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      print("❌ Lỗi lấy nhật ký hoạt động: $e");
    }
    return [];
  }

  static Future<Map<String, dynamic>> runQuickScene(String sceneId) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/scenes/$sceneId/run'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return {"success": true, "message": body['message'] ?? "Đã kích hoạt ngữ cảnh!"};
      }
      return {
        "success": false,
        "message": _extractError(response, "Không thể chạy ngữ cảnh"),
      };
    } catch (e) {
      return {"success": false, "message": "Lỗi kết nối Server: $e"};
    }
  }

  // === THỐNG KÊ THỰC TẾ ===

  static Future<Map<String, dynamic>?> getAnalyticsSummary() async {
    try {
      final response = await http
          .get(
            Uri.parse('${Constants.baseUrl}/analytics/summary'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      }
    } catch (e) {
      print("❌ Lỗi lấy thống kê: $e");
    }
    return null;
  }

  // === CẢM BIẾN & LỊCH TRÌNH ===

  static Future<bool> getStatus(String deviceId) async {
    try {
      final response = await http.get(
        Uri.parse('${Constants.baseUrl}/device/$deviceId'),
        headers: await _authHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['status'];
      }
    } catch (e) {
      print("Lỗi kết nối Server: $e");
    }
    return false;
  }

  static Future<Map<String, dynamic>?> getLatestPower() async {
    try {
      final response = await http
          .get(
            Uri.parse('${Constants.baseUrl}/sensors/power/latest'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      }
    } catch (e) {
      print("❌ Lỗi lấy điện năng PZEM: $e");
    }
    return null;
  }

  static Future<Map<String, dynamic>?> getSensorData() async {
    try {
      final response = await http
          .get(
            Uri.parse('${Constants.baseUrl}/sensors/latest'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return jsonDecode(utf8.decode(response.bodyBytes));
      }
    } catch (e) {
      print("Lỗi lấy dữ liệu cảm biến: $e");
    }
    return null;
  }

  static Future<List<dynamic>> getSchedules() async {
    try {
      final response = await http
          .get(
            Uri.parse('${Constants.baseUrl}/schedules'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return jsonDecode(utf8.decode(response.bodyBytes));
      }
    } catch (e) {
      print("Lỗi lấy danh sách lịch trình: $e");
    }
    return [];
  }

  static Future<bool> createSchedule(Map<String, dynamic> scheduleData) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/schedules'),
            headers: await _authHeaders(json: true),
            body: jsonEncode(scheduleData),
          )
          .timeout(const Duration(seconds: 15));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      print("Lỗi tạo lịch trình: $e");
    }
    return false;
  }

  static Future<bool> deleteSchedule(String scheduleId) async {
    try {
      final response = await http
          .delete(
            Uri.parse('${Constants.baseUrl}/schedules/$scheduleId'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      return response.statusCode == 200;
    } catch (e) {
      print("Lỗi xóa lịch trình: $e");
    }
    return false;
  }

  static Future<bool> toggleSchedule(String scheduleId) async {
    try {
      final response = await http
          .put(
            Uri.parse('${Constants.baseUrl}/schedules/$scheduleId/toggle'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      return response.statusCode == 200;
    } catch (e) {
      print("Lỗi đổi trạng thái lịch trình: $e");
    }
    return false;
  }

  // --- TRỢ LÝ AI ---

  static Future<Map<String, dynamic>?> sendVoiceCommand(
    String text, {
    String assistantName = 'Nova',
    String sessionId = 'default',
    String voice = 'edge_female',
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/ai/chat'),
            headers: await _authHeaders(json: true),
            body: jsonEncode({
              "message": text,
              "assistant_name": assistantName,
              "session_id": sessionId,
              "voice": voice,
            }),
          )
          .timeout(const Duration(seconds: 24));

      if (response.statusCode == 200) {
        return jsonDecode(utf8.decode(response.bodyBytes));
      }
    } catch (e) {
      print("Lỗi AI Chat: $e");
    }
    return null;
  }

  static Future<bool> resetAiChat({String sessionId = 'default'}) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/ai/reset'),
            headers: await _authHeaders(json: true),
            body: jsonEncode({"session_id": sessionId}),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<({Uint8List bytes, String mimeType})?> synthesizeSpeech(
    String text, {
    String voice = 'edge_female',
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/ai/tts'),
            headers: await _authHeaders(json: true),
            body: jsonEncode({"text": text, "voice": voice}),
          )
          .timeout(const Duration(seconds: 16));

      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        final contentType = response.headers['content-type'] ?? 'audio/mpeg';
        return (bytes: response.bodyBytes, mimeType: contentType.split(';').first.trim());
      }
    } catch (e) {
      print("Lỗi TTS Server: $e");
    }
    return null;
  }

  // === ESP32-CAM ===

  static Future<Map<String, dynamic>?> getCameraStatus() async {
    try {
      final response = await http
          .get(
            Uri.parse('${Constants.baseUrl}/camera/status'),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return jsonDecode(utf8.decode(response.bodyBytes));
      }
    } catch (e) {
      print("❌ Lỗi lấy Camera status: $e");
    }
    return null;
  }

  static Future<bool> controlCameraFlash(bool turnOn) async {
    try {
      final response = await http
          .post(
            Uri.parse('${Constants.baseUrl}/camera/flash'),
            headers: await _authHeaders(json: true),
            body: jsonEncode({"action": turnOn ? "on" : "off"}),
          )
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200;
    } catch (e) {
      print("❌ Lỗi điều khiển Flash: $e");
      return false;
    }
  }
}
