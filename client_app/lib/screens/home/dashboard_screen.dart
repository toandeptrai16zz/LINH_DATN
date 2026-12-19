import 'dart:async';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_mjpeg/flutter_mjpeg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/biometric_service.dart';
import '../../services/credential_storage_service.dart';
import '../../services/voice_service.dart';
import '../../services/websocket_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/constants.dart';
import '../../widgets/device_card.dart';
import '../../widgets/env_info_card.dart';
import '../../widgets/liquid_glass.dart';
import '../auth/login_screen.dart';
import '../automation/schedule_screen.dart';
import '../device/share_device_screen.dart';

typedef JsonMap = Map<String, dynamic>;
typedef LangDict = Map<String, String>;

final Map<String, LangDict> _appData = {
  'vi': {
    'nav_home': 'Trang chủ',
    'nav_auto': 'Lịch trình',
    'nav_analytics': 'Thống kê',
    'nav_settings': 'Cài đặt',
    'welcome': 'Chào mừng trở lại',
    'my_devices': 'Thiết bị của tôi',
    'temp': 'Nhiệt độ',
    'hum': 'Độ ẩm',
    'auto_title': 'Lịch trình',
    'add_schedule': 'Thêm lịch trình',
    'repeat': 'Lặp lại theo ngày',
    'save_schedule': 'Lưu lịch trình',
    'delete_schedule': 'Đã xóa lịch trình!',
    'analytics_title': 'Thống kê',
    'total_power': 'Tổng điện năng',
    'weekly_usage': 'Tiêu thụ tuần này',
    'device_usage': 'Thiết bị tiêu thụ',
    'settings_title': 'Cài đặt',
    'general': 'CHUNG',
    'security': 'TÀI KHOẢN & BẢO MẬT',
    'push_notif': 'Thông báo đẩy',
    'language': 'Ngôn ngữ',
    'theme': 'Nền Aurora sâu',
    'device': 'THIẾT BỊ',
    'ai_config': 'Cấu hình AI',
    'automation': 'Tự động hóa',
    'logout': 'Đăng xuất',
    'confirm_logout': 'Bạn có chắc chắn muốn đăng xuất không?',
    'cancel': 'Hủy',
    'add_device': 'Thêm thiết bị',
    'add_now': 'Thêm ngay',
  },
  'en': {
    'nav_home': 'Home',
    'nav_auto': 'Automation',
    'nav_analytics': 'Analytics',
    'nav_settings': 'Settings',
    'welcome': 'Welcome Home',
    'my_devices': 'My Devices',
    'temp': 'Temperature',
    'hum': 'Humidity',
    'auto_title': 'Automation',
    'add_schedule': 'Add Schedule',
    'repeat': 'Repeat Days',
    'save_schedule': 'Save Schedule',
    'delete_schedule': 'Schedule deleted!',
    'analytics_title': 'Analytics',
    'total_power': 'Total Power',
    'weekly_usage': 'Weekly Usage',
    'device_usage': 'Device Consumption',
    'settings_title': 'Settings',
    'general': 'GENERAL',
    'security': 'ACCOUNT & SECURITY',
    'push_notif': 'Push Notifications',
    'language': 'Language',
    'theme': 'Deep Aurora Theme',
    'device': 'DEVICE',
    'ai_config': 'AI Configuration',
    'automation': 'Automation',
    'logout': 'Log Out',
    'confirm_logout': 'Are you sure you want to log out?',
    'cancel': 'Cancel',
    'add_device': 'Add Device',
    'add_now': 'Add Now',
  }
};

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;
  String _currentLang = 'vi';
  bool _isDarkMode = true;
  String _userName = "";
  String _userEmail = "";
  String _userAvatar = "";

  void _changeLanguage(String langCode) => setState(() => _currentLang = langCode);
  void _toggleTheme(bool isDark) => setState(() => _isDarkMode = isDark);
  String tr(String key) => _appData[_currentLang]?[key] ?? key;

  late stt.SpeechToText _speech;
  bool _isListening = false;
  String _spokenText = "";
  String _aiReply = "";
  bool _isProcessingAI = false;
  String _targetLocaleId = "vi-VN";
  bool _speechInitialized = false;

  @override
  void initState() {
    super.initState();
    _speech = stt.SpeechToText();
    _initSpeech();
    _loadUserInfo();
  }

  Future<void> _loadUserInfo() async {
    final prefs = await SharedPreferences.getInstance();
    final needsPassword = prefs.getBool('needs_password') ?? false;
    if (!mounted) return;
    setState(() {
      _userName = prefs.getString('user_name') ?? "Khách";
      _userEmail = prefs.getString('user_email') ?? "guest@aiot.vn";
      _userAvatar = prefs.getString('user_avatar') ?? "";
    });
    if (needsPassword && _userEmail.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showSetPasswordDialog();
      });
    }
  }

  void _showSetPasswordDialog() {
    final passCtrl = TextEditingController();
    bool saving = false;
    bool obscure = true;
    bool enableFaceId = true;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'SetPassword',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 240),
      transitionBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween(begin: 0.92, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
      pageBuilder: (dialogCtx, _, __) => StatefulBuilder(
        builder: (ctx, setDialogState) => Center(
          child: Material(
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: LiquidGlassBox(
                borderRadius: 28,
                blur: 28,
                opacity: 0.18,
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.key_rounded, color: Color(0xFF38BDF8), size: 22),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "Lưu mật khẩu & Face ID",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      "Đặt mật khẩu cho $_userEmail để app ghi nhớ tài khoản Gmail + mật khẩu và mở khóa nhanh bằng Face ID cho những lần sau.",
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    LiquidGlassTextField(
                      controller: passCtrl,
                      hintText: "Mật khẩu mới (>= 6 ký tự)",
                      prefixIcon: Icons.lock_outline_rounded,
                      obscureText: obscure,
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                          color: Colors.white60,
                          size: 20,
                        ),
                        onPressed: () => setDialogState(() => obscure = !obscure),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.face_retouching_natural_rounded,
                            color: Color(0xFF7DD3FC),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              "Bật đăng nhập bằng Face ID",
                              style: TextStyle(color: Colors.white, fontSize: 13.5),
                            ),
                          ),
                          Transform.scale(
                            scale: 0.82,
                            child: CupertinoSwitch(
                              value: enableFaceId,
                              activeTrackColor: const Color(0xFF38BDF8),
                              onChanged: (v) => setDialogState(() => enableFaceId = v),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: LiquidGlassButton(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            opacity: 0.10,
                            onTap: () async {
                              final prefs = await SharedPreferences.getInstance();
                              await prefs.setBool('needs_password', false);
                              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            },
                            child: const Text("Để sau", style: TextStyle(color: Colors.white70)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: LiquidGlassButton(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            tint: const Color(0xFF38BDF8),
                            opacity: 0.34,
                            isLoading: saving,
                            onTap: () async {
                              final pw = passCtrl.text.trim();
                              if (pw.length < 6) {
                                showLiquidGlassSnackBar(
                                  context,
                                  "Mật khẩu cần tối thiểu 6 ký tự",
                                  isError: true,
                                );
                                return;
                              }
                              setDialogState(() => saving = true);
                              final res = await AuthService.setPassword(
                                _userEmail,
                                pw,
                                enableBiometric: enableFaceId,
                              );
                              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                              if (mounted) {
                                showLiquidGlassSnackBar(
                                  context,
                                  res['message'] ?? '',
                                  isSuccess: res['success'] == true,
                                  isError: res['success'] != true,
                                );
                              }
                            },
                            child: const Text(
                              "Lưu lại",
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _initSpeech() async {
    try {
      _speechInitialized = await _speech.initialize(
        debugLogging: false,
        onStatus: (val) {
          if (val == 'done' || val == 'notListening') {
            if (mounted) setState(() => _isListening = false);
            if (_spokenText.trim().isNotEmpty && !_isProcessingAI) {
              _processVoiceCommand(_spokenText);
            }
          }
        },
        onError: (_) {
          if (mounted) setState(() => _isListening = false);
        },
      );
      if (_speechInitialized) {
        final locales = await _speech.locales();
        try {
          final viLocale = locales.firstWhere(
            (l) => l.localeId == 'vi_VN' || l.localeId == 'vi-VN',
            orElse: () => locales.firstWhere(
              (l) => l.localeId.toLowerCase().contains('vi'),
              orElse: () => locales.first,
            ),
          );
          _targetLocaleId = viLocale.localeId.replaceAll('_', '-');
        } catch (_) {
          _targetLocaleId = "vi-VN";
        }
      }
    } catch (_) {}
  }

  void _listen() async {
    if (!_isListening) {
      if (!_speechInitialized) await _initSpeech();
      if (_speechInitialized) {
        setState(() {
          _isListening = true;
          _spokenText = "";
          _aiReply = "";
        });
        await _speech.listen(
          onResult: (val) {
            if (mounted) setState(() => _spokenText = val.recognizedWords);
          },
          localeId: _targetLocaleId,
          onDevice: false,
          listenMode: stt.ListenMode.dictation,
          pauseFor: const Duration(seconds: 5),
          listenFor: const Duration(seconds: 30),
          partialResults: true,
          cancelOnError: true,
        );
      }
    } else {
      if (mounted) setState(() => _isListening = false);
      await _speech.stop();
    }
  }

  Future<void> _processVoiceCommand(String text) async {
    setState(() {
      _isProcessingAI = true;
      _aiReply = "Đang xử lý...";
      _spokenText = text;
    });
    final result = await ApiService.sendVoiceCommand(text);
    if (!mounted) return;
    if (result != null && result.containsKey('reply')) {
      setState(() {
        _aiReply = result['reply'];
        _isProcessingAI = false;
        _spokenText = "";
      });
      await VoiceService.speak(result['reply'].toString());
    } else {
      setState(() {
        _aiReply = "Xin lỗi, tổng đài AI đang bận.";
        _isProcessingAI = false;
      });
    }
  }

  void _showTextCommandDialog() {
    final textController = TextEditingController();
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'AIChat',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 240),
      transitionBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween(begin: 0.92, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
      pageBuilder: (ctx, _, __) => Center(
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: LiquidGlassBox(
              borderRadius: 28,
              blur: 28,
              opacity: 0.18,
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, color: Color(0xFF38BDF8), size: 22),
                      SizedBox(width: 10),
                      Text(
                        "Trợ lý AI SmartHome",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  LiquidGlassTextField(
                    controller: textController,
                    hintText: "Ví dụ: bật đèn phòng ngủ",
                    prefixIcon: Icons.chat_bubble_outline_rounded,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: LiquidGlassButton(
                          borderRadius: 16,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          opacity: 0.10,
                          onTap: () => Navigator.pop(ctx),
                          child: const Text("Hủy", style: TextStyle(color: Colors.white70)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: LiquidGlassButton(
                          borderRadius: 16,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          tint: const Color(0xFF38BDF8),
                          opacity: 0.34,
                          onTap: () {
                            Navigator.pop(ctx);
                            if (textController.text.trim().isNotEmpty) {
                              _processVoiceCommand(textController.text.trim());
                            }
                          },
                          child: const Text(
                            "Gửi lệnh",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeColors = AppThemeColors(_isDarkMode);
    final screens = [
      _HomeTab(
        lang: _currentLang,
        tr: tr,
        theme: themeColors,
        userName: _userName,
        userAvatar: _userAvatar,
      ),
      AutomationTab(lang: _currentLang, tr: tr, theme: themeColors),
      _AnalyticsTab(lang: _currentLang, tr: tr, theme: themeColors),
      _SettingsTab(
        lang: _currentLang,
        tr: tr,
        theme: themeColors,
        onLanguageChanged: _changeLanguage,
        isDarkMode: _isDarkMode,
        onThemeChanged: _toggleTheme,
        userName: _userName,
        userEmail: _userEmail,
        userAvatar: _userAvatar,
        onSetPasswordTap: _showSetPasswordDialog,
      ),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      extendBody: true,
      body: LiquidMeshBackground(
        isDark: _isDarkMode,
        child: SafeArea(
          bottom: false,
          child: IndexedStack(index: _selectedIndex, children: screens),
        ),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            LiquidGlassBox(
              borderRadius: 30,
              blur: 28,
              opacity: 0.14,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildNavItem(0, Icons.home_rounded, tr('nav_home')),
                  _buildNavItem(1, Icons.auto_mode_rounded, tr('nav_auto')),
                  const SizedBox(width: 56),
                  _buildNavItem(2, Icons.bar_chart_rounded, tr('nav_analytics')),
                  _buildNavItem(3, Icons.settings_rounded, tr('nav_settings')),
                ],
              ),
            ),
            Positioned(
              top: -18,
              child: GestureDetector(
                onTap: _showTextCommandDialog,
                onLongPress: _listen,
                onLongPressUp: () {
                  if (_isListening) {
                    _speech.stop();
                    setState(() => _isListening = false);
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: _isListening || _isProcessingAI
                          ? [const Color(0xFFA855F7), const Color(0xFFEC4899)]
                          : [const Color(0xFF38BDF8), const Color(0xFF6366F1)],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.45),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (_isListening || _isProcessingAI
                                ? const Color(0xFFEC4899)
                                : const Color(0xFF38BDF8))
                            .withValues(alpha: 0.55),
                        blurRadius: 22,
                      ),
                    ],
                  ),
                  child: Icon(
                    _isProcessingAI ? Icons.hourglass_top_rounded : Icons.mic_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomSheet: _aiReply.isNotEmpty || _spokenText.isNotEmpty
          ? Container(
              color: Colors.transparent,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 94),
              child: LiquidGlassBox(
                borderRadius: 24,
                blur: 26,
                opacity: 0.18,
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_spokenText.isNotEmpty)
                      Text(
                        "Bạn: \"$_spokenText\"",
                        style: GoogleFonts.outfit(
                          color: Colors.white70,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    if (_aiReply.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          "Nhà: $_aiReply",
                          style: GoogleFonts.outfit(
                            color: const Color(0xFF7DD3FC),
                            fontWeight: FontWeight.bold,
                            fontSize: 15.5,
                          ),
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => setState(() {
                          _aiReply = "";
                          _spokenText = "";
                        }),
                        child: const Text("Đóng", style: TextStyle(color: Colors.white70)),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final active = _selectedIndex == index;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _selectedIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: active ? const Color(0xFF38BDF8).withValues(alpha: 0.22) : Colors.transparent,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: active ? const Color(0xFF38BDF8) : Colors.white60),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? Colors.white : Colors.white54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeTab extends StatefulWidget {
  final String lang;
  final Function(String) tr;
  final AppThemeColors theme;
  final String userName;
  final String userAvatar;
  const _HomeTab({
    required this.lang,
    required this.tr,
    required this.theme,
    required this.userName,
    required this.userAvatar,
  });
  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  bool isLoading = true;
  String currentTemp = "--";
  String currentHum = "--";
  StreamSubscription? _wsSubscription;
  List<JsonMap> devices = [];

  @override
  void initState() {
    super.initState();
    try {
      AwesomeNotifications().isNotificationAllowed().then((ok) {
        if (!ok) AwesomeNotifications().requestPermissionToSendNotifications();
      });
    } catch (_) {}
    _loadAllDevices();
    _connectWebSocket();
  }

  void _connectWebSocket() {
    final ws = WebSocketService();
    ws.connect();
    _wsSubscription = ws.stream.listen((payload) {
      if (!mounted) return;
      final event = payload['event'] ?? payload['type'] ?? 'unknown';
      final data = payload['data'] ?? payload;

      if (event == 'sensor') {
        setState(() {
          currentTemp = data['temperature']?.toString() ?? currentTemp;
          currentHum = data['humidity']?.toString() ?? currentHum;
        });
      } else if (event == 'device_update') {
        final idx = devices.indexWhere((d) => d['device_id'] == data['device_id']);
        if (idx != -1) {
          setState(() => devices[idx]['status'] = data['status'] as bool? ?? false);
        }
      } else if (event == 'device_added') {
        final id = data['device_id'] as String?;
        if (id != null && !devices.any((d) => d['device_id'] == id)) {
          setState(() => devices.add(JsonMap.from(data)));
        }
      } else if (event == 'device_updated') {
        final idx = devices.indexWhere((d) => d['device_id'] == data['device_id']);
        if (idx != -1) {
          setState(() => devices[idx].addAll(JsonMap.from(data)));
        }
      } else if (event == 'device_deleted') {
        setState(() => devices.removeWhere((d) => d['device_id'] == data['device_id']));
      } else if (event == 'ai_alert') {
        final msg = payload['message']?.toString() ?? "Thông báo từ AI SmartHome";
        final alertType = payload['alert_type']?.toString() ?? 'info';
        if (alertType == 'security') {
          try {
            AwesomeNotifications().createNotification(
              content: NotificationContent(
                id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
                channelKey: 'alerts_channel',
                title: 'Cảnh báo an ninh AI',
                body: msg,
              ),
            );
          } catch (_) {}
          showLiquidGlassSnackBar(context, msg, isError: true);
        } else {
          showLiquidGlassSnackBar(context, msg);
        }
      } else if (event == 'init') {
        final sensor = data['sensor'] as JsonMap?;
        if (sensor != null) {
          currentTemp = sensor['temperature']?.toString() ?? currentTemp;
          currentHum = sensor['humidity']?.toString() ?? currentHum;
        }
        final devList = data['devices'] as List<dynamic>?;
        if (devList != null) {
          setState(() {
            devices = devList.map((d) => JsonMap.from(d as Map)).toList();
            isLoading = false;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _wsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadAllDevices() async {
    final allDevices = await ApiService.getAllDevices();
    final sensorData = await ApiService.getSensorData();
    if (mounted) {
      setState(() {
        devices = allDevices;
        if (sensorData != null) {
          currentTemp = sensorData['temperature']?.toString() ?? "--";
          currentHum = sensorData['humidity']?.toString() ?? "--";
        }
        isLoading = false;
      });
    }
  }

  Future<void> _toggleDevice(String deviceId, bool newState) async {
    final idx = devices.indexWhere((d) => d['device_id'] == deviceId);
    if (idx == -1) return;
    setState(() => devices[idx]['status'] = newState);
    if (!await ApiService.toggleDevice(deviceId, newState) && mounted) {
      setState(() => devices[idx]['status'] = !newState);
      showLiquidGlassSnackBar(context, "Không thể gửi lệnh điều khiển!", isError: true);
    }
  }

  IconData _getIcon(String? type) => switch (type) {
        'light' || 'led' => Icons.lightbulb_rounded,
        'fan' => Icons.mode_fan_off_rounded,
        'ac' => Icons.ac_unit_rounded,
        'door' => Icons.lock_rounded,
        _ => Icons.devices_rounded,
      };

  Color _getColor(String? type) => switch (type) {
        'light' || 'led' => const Color(0xFFFBBF24),
        'fan' => const Color(0xFF34D399),
        'ac' => const Color(0xFF38BDF8),
        'door' => const Color(0xFF818CF8),
        _ => const Color(0xFF38BDF8),
      };

  Future<void> _showCameraStream() async {
    final camData = await ApiService.getCameraStatus();
    if (!mounted) return;
    if (camData == null || camData['success'] != true) {
      showLiquidGlassSnackBar(context, "ESP32-CAM hiện đang Offline", isError: true);
      return;
    }
    bool flashOn = false;
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'CameraStream',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (dialogCtx, _, __) => StatefulBuilder(
        builder: (ctx, setCamState) => Center(
          child: Material(
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: LiquidGlassBox(
                borderRadius: 28,
                blur: 28,
                opacity: 0.18,
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFB7185),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              "ESP32-CAM Live",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(dialogCtx),
                          icon: const Icon(Icons.close_rounded, color: Colors.white70),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: SizedBox(
                        height: 220,
                        width: double.infinity,
                        child: Mjpeg(
                          isLive: true,
                          stream: camData['url'],
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    LiquidGlassButton(
                      borderRadius: 16,
                      tint: flashOn ? const Color(0xFFFBBF24) : Colors.white,
                      opacity: flashOn ? 0.30 : 0.14,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      onTap: () async {
                        final next = !flashOn;
                        final ok = await ApiService.controlCameraFlash(next);
                        if (ok) setCamState(() => flashOn = next);
                      },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            flashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                            color: flashOn ? const Color(0xFFFBBF24) : Colors.white70,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            flashOn ? "Tắt đèn Flash" : "Bật đèn Flash",
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showDeviceActions(JsonMap device) {
    final id = device['device_id'] as String? ?? '';
    final name = device['name'] as String? ?? id;
    final room = device['room'] as String? ?? 'Phòng Khách';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: LiquidGlassBox(
          borderRadius: 28,
          blur: 28,
          opacity: 0.18,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                "$room • $id",
                style: TextStyle(color: Colors.white.withValues(alpha: 0.60), fontSize: 12.5),
              ),
              const SizedBox(height: 16),
              LiquidGlassButton(
                borderRadius: 16,
                opacity: 0.16,
                tint: const Color(0xFF38BDF8),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    CupertinoPageRoute(
                      builder: (_) => ShareDeviceScreen(deviceName: name, roomName: room),
                    ),
                  );
                },
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.share_rounded, color: Colors.white, size: 19),
                    SizedBox(width: 8),
                    Text("Chia sẻ thiết bị", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              LiquidGlassButton(
                borderRadius: 16,
                opacity: 0.22,
                tint: const Color(0xFFFB7185),
                onTap: () async {
                  Navigator.pop(ctx);
                  final ok = await ApiService.deleteDevice(id);
                  if (!mounted) return;
                  if (ok) {
                    setState(() => devices.removeWhere((d) => d['device_id'] == id));
                    showLiquidGlassSnackBar(context, "Đã xóa $name", isSuccess: true);
                  } else {
                    showLiquidGlassSnackBar(context, "Không thể xóa thiết bị", isError: true);
                  }
                },
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.delete_outline_rounded, color: Color(0xFFFDA4AF), size: 19),
                    SizedBox(width: 8),
                    Text("Xóa thiết bị", style: TextStyle(color: Color(0xFFFDA4AF), fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddDeviceDialog() {
    final nameCtrl = TextEditingController();
    final idCtrl = TextEditingController();
    final roomCtrl = TextEditingController(text: "Phòng Khách");
    String selectedType = "light";
    bool saving = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            14,
            0,
            14,
            MediaQuery.of(ctx).viewInsets.bottom + 14,
          ),
          child: LiquidGlassBox(
            borderRadius: 30,
            blur: 30,
            opacity: 0.18,
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.tr('add_device'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                LiquidGlassTextField(
                  controller: nameCtrl,
                  hintText: "Tên thiết bị (vd: Đèn Bàn)",
                  prefixIcon: Icons.label_outline_rounded,
                ),
                const SizedBox(height: 10),
                LiquidGlassTextField(
                  controller: idCtrl,
                  hintText: "Device ID (vd: led_3)",
                  prefixIcon: Icons.memory_rounded,
                ),
                const SizedBox(height: 10),
                LiquidGlassTextField(
                  controller: roomCtrl,
                  hintText: "Phòng (vd: Phòng Khách)",
                  prefixIcon: Icons.meeting_room_outlined,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    ('light', 'Đèn', Icons.lightbulb_rounded),
                    ('fan', 'Quạt', Icons.mode_fan_off_rounded),
                    ('ac', 'Điều hòa', Icons.ac_unit_rounded),
                    ('door', 'Cửa', Icons.lock_rounded),
                  ].map((item) {
                    final active = selectedType == item.$1;
                    return GestureDetector(
                      onTap: () => setSheetState(() => selectedType = item.$1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: active
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                              : Colors.white.withValues(alpha: 0.08),
                          border: Border.all(
                            color: active
                                ? const Color(0xFF38BDF8)
                                : Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(item.$3, size: 15, color: active ? Colors.white : Colors.white70),
                            const SizedBox(width: 6),
                            Text(
                              item.$2,
                              style: TextStyle(
                                color: active ? Colors.white : Colors.white70,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                LiquidGlassButton(
                  tint: const Color(0xFF38BDF8),
                  opacity: 0.34,
                  isLoading: saving,
                  onTap: () async {
                    if (nameCtrl.text.trim().isEmpty || idCtrl.text.trim().isEmpty) {
                      showLiquidGlassSnackBar(
                        context,
                        "Vui lòng nhập Tên thiết bị và Device ID",
                        isError: true,
                      );
                      return;
                    }
                    setSheetState(() => saving = true);
                    final ok = await ApiService.createDevice({
                      "device_id": idCtrl.text.trim(),
                      "name": nameCtrl.text.trim(),
                      "type": selectedType,
                      "room": roomCtrl.text.trim().isEmpty ? "Phòng Khách" : roomCtrl.text.trim(),
                    });
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (!mounted) return;
                    if (ok) {
                      showLiquidGlassSnackBar(context, "Đã thêm thiết bị mới!", isSuccess: true);
                      _loadAllDevices();
                    } else {
                      showLiquidGlassSnackBar(context, "Không thể thêm thiết bị", isError: true);
                    }
                  },
                  child: Text(
                    widget.tr('add_now'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: const Color(0xFF38BDF8),
      backgroundColor: const Color(0xFF111B2E),
      onRefresh: _loadAllDevices,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 115),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF38BDF8), width: 1.6),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF38BDF8).withValues(alpha: 0.3),
                              blurRadius: 14,
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: widget.userAvatar.isNotEmpty
                              ? Image.network(
                                  widget.userAvatar,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const Icon(Icons.person_rounded, color: Colors.white),
                                )
                              : const Icon(Icons.person_rounded, color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.tr('welcome'),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.65),
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              widget.userName.isEmpty ? "SmartHome" : widget.userName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  children: [
                    LiquidGlassButton(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(11),
                      tint: const Color(0xFF22D3EE),
                      opacity: 0.18,
                      onTap: _showCameraStream,
                      child: const Icon(Icons.videocam_rounded, color: Color(0xFF67E8F9), size: 20),
                    ),
                    const SizedBox(width: 10),
                    LiquidGlassButton(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(11),
                      tint: const Color(0xFF38BDF8),
                      opacity: 0.28,
                      onTap: _showAddDeviceDialog,
                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: EnvInfoCard(
                    title: widget.tr('temp'),
                    value: currentTemp,
                    unit: "°C",
                    icon: Icons.thermostat_rounded,
                    iconColor: const Color(0xFFFB923C),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: EnvInfoCard(
                    title: widget.tr('hum'),
                    value: currentHum,
                    unit: "%",
                    icon: Icons.water_drop_rounded,
                    iconColor: const Color(0xFF38BDF8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.tr('my_devices'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  "${devices.where((d) => d['status'] == true).length}/${devices.length} ON",
                  style: const TextStyle(
                    color: Color(0xFF7DD3FC),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator(color: Color(0xFF38BDF8))),
              )
            else if (devices.isEmpty)
              const LiquidGlassBox(
                borderRadius: 24,
                opacity: 0.12,
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    "Chưa có thiết bị nào. Bấm nút + để thêm.",
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
              )
            else
              Column(children: _buildGroupedDevices()),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildGroupedDevices() {
    final Map<String, List<JsonMap>> grouped = {};
    for (final d in devices) {
      final room = (d['room'] as String?)?.isNotEmpty == true ? d['room'] as String : 'Khác';
      grouped.putIfAbsent(room, () => []).add(d);
    }

    final widgets = <Widget>[];
    grouped.forEach((room, list) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10, top: 6),
          child: Row(
            children: [
              Text(
                room,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  "${list.length}",
                  style: const TextStyle(
                    color: Color(0xFF7DD3FC),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      widgets.add(
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 1.04,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
          ),
          itemCount: list.length,
          itemBuilder: (context, i) {
            final d = list[i];
            final id = d['device_id'] as String? ?? '';
            final name = d['name'] as String? ?? id;
            final isOn = d['status'] as bool? ?? false;
            final color = _getColor(d['type'] as String?);
            return DeviceCard(
              name: name,
              room: room,
              icon: _getIcon(d['type'] as String?),
              isOn: isOn,
              activeColor: color,
              statusText: isOn
                  ? (widget.lang == 'en' ? "Active" : "Đang bật")
                  : (widget.lang == 'en' ? "Off" : "Đã tắt"),
              onTap: () => _toggleDevice(id, !isOn),
              onLongPress: () => _showDeviceActions(d),
              onToggle: (v) => _toggleDevice(id, v),
            );
          },
        ),
      );
      widgets.add(const SizedBox(height: 12));
    });
    return widgets;
  }
}

class _AnalyticsTab extends StatelessWidget {
  final String lang;
  final Function(String) tr;
  final AppThemeColors theme;
  const _AnalyticsTab({required this.lang, required this.tr, required this.theme});

  static const _weeklyValues = [
    ('T2', 0.48, '5.2'),
    ('T3', 0.62, '6.8'),
    ('T4', 0.55, '6.0'),
    ('T5', 0.78, '8.5'),
    ('T6', 0.68, '7.4'),
    ('T7', 0.90, '9.8'),
    ('CN', 0.72, '7.9'),
  ];

  static const _deviceUsage = [
    ('Điều hòa Phòng Khách', '18.4 kWh', 0.68, Color(0xFF38BDF8), Icons.ac_unit_rounded),
    ('Hệ thống Đèn LED', '11.2 kWh', 0.44, Color(0xFFFBBF24), Icons.lightbulb_rounded),
    ('Quạt Thông Minh', '7.6 kWh', 0.30, Color(0xFF34D399), Icons.mode_fan_off_rounded),
    ('ESP32-CAM & Cảm biến', '5.3 kWh', 0.22, Color(0xFF818CF8), Icons.videocam_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 115),
      children: [
        Text(
          tr('analytics_title'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 16),
        LiquidGlassBox(
          borderRadius: 26,
          tint: const Color(0xFF38BDF8),
          opacity: 0.22,
          padding: const EdgeInsets.all(22),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('total_power'),
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13.5),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    "42.5 kWh",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF34D399).withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      "↓ 8.4% so với tuần trước",
                      style: TextStyle(
                        color: Color(0xFF6EE7B7),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFFBBF24).withValues(alpha: 0.18),
                  border: Border.all(color: const Color(0xFFFBBF24).withValues(alpha: 0.5)),
                ),
                child: const Icon(Icons.bolt_rounded, color: Color(0xFFFBBF24), size: 36),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        LiquidGlassBox(
          borderRadius: 26,
          opacity: 0.13,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('weekly_usage'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 135,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: _weeklyValues.map((day) {
                    final isPeak = day.$2 >= 0.85;
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          day.$3,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 10.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 24,
                          height: 86 * day.$2,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: isPeak
                                  ? [const Color(0xFF38BDF8), const Color(0xFF818CF8)]
                                  : [
                                      const Color(0xFF38BDF8).withValues(alpha: 0.65),
                                      const Color(0xFF38BDF8).withValues(alpha: 0.18),
                                    ],
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: isPeak ? 0.45 : 0.18),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          day.$1,
                          style: TextStyle(
                            color: isPeak ? const Color(0xFF7DD3FC) : Colors.white70,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          tr('device_usage'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        ..._deviceUsage.map((item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: LiquidGlassBox(
                borderRadius: 20,
                opacity: 0.11,
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: item.$4.withValues(alpha: 0.20),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(item.$5, color: item.$4, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                item.$1,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                item.$2,
                                style: TextStyle(
                                  color: item.$4,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: item.$3,
                              minHeight: 6,
                              backgroundColor: Colors.white.withValues(alpha: 0.10),
                              valueColor: AlwaysStoppedAnimation<Color>(item.$4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )),
      ],
    );
  }
}

class _SettingsTab extends StatefulWidget {
  final String lang;
  final Function(String) tr;
  final Function(String) onLanguageChanged;
  final AppThemeColors theme;
  final bool isDarkMode;
  final Function(bool) onThemeChanged;
  final String userName;
  final String userEmail;
  final String userAvatar;
  final VoidCallback onSetPasswordTap;

  const _SettingsTab({
    required this.lang,
    required this.tr,
    required this.onLanguageChanged,
    required this.theme,
    required this.isDarkMode,
    required this.onThemeChanged,
    required this.userName,
    required this.userEmail,
    required this.userAvatar,
    required this.onSetPasswordTap,
  });

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  bool _notifEnabled = true;
  bool _faceIdEnabled = true;
  int _savedAccountCount = 0;
  String _selectedVoiceId = 'google_vi';

  @override
  void initState() {
    super.initState();
    _loadSecurityPreferences();
  }

  @override
  void didUpdateWidget(covariant _SettingsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userEmail != widget.userEmail) {
      _loadSecurityPreferences();
    }
  }

  Future<void> _loadSecurityPreferences() async {
    final accounts = await CredentialStorageService.getSavedAccounts();
    final current = await CredentialStorageService.getAccountByEmail(widget.userEmail);
    final voiceId = await VoiceService.getSelectedVoice();
    if (!mounted) return;
    setState(() {
      _savedAccountCount = accounts.length;
      _faceIdEnabled = current?.biometricEnabled ?? true;
      _selectedVoiceId = voiceId;
    });
  }

  void _showVoicePickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: LiquidGlassBox(
            borderRadius: 28,
            blur: 28,
            opacity: 0.18,
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.record_voice_over_rounded, color: Color(0xFF38BDF8), size: 22),
                    SizedBox(width: 10),
                    Text(
                      "Giọng nói Trợ lý AI",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ...VoiceService.options.map((opt) {
                  final active = _selectedVoiceId == opt.id;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GestureDetector(
                      onTap: () async {
                        await VoiceService.setSelectedVoice(opt.id);
                        setSheetState(() => _selectedVoiceId = opt.id);
                        if (mounted) setState(() => _selectedVoiceId = opt.id);
                        VoiceService.speak(
                          "Xin chào, mình là trợ lý nhà thông minh đây!",
                          overrideVoice: opt.id,
                        );
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: active
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.24)
                              : Colors.white.withValues(alpha: 0.08),
                          border: Border.all(
                            color: active
                                ? const Color(0xFF38BDF8)
                                : Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    opt.label,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    opt.subtitle,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.65),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              active
                                  ? Icons.volume_up_rounded
                                  : Icons.play_circle_outline_rounded,
                              color: active ? const Color(0xFF7DD3FC) : Colors.white60,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleFaceId(bool value) async {
    if (value) {
      final result = await BiometricService.authenticate(
        context,
        accountLabel: widget.userEmail,
        reason: 'Xác nhận Face ID để bật mở khóa nhanh',
      );
      if (!mounted) return;
      if (!result.authenticated) {
        showLiquidGlassSnackBar(context, result.message);
        return;
      }
    }
    await CredentialStorageService.setBiometricEnabled(widget.userEmail, value);
    if (!mounted) return;
    setState(() => _faceIdEnabled = value);
    showLiquidGlassSnackBar(
      context,
      value ? "Đã bật đăng nhập nhanh bằng Face ID!" : "Đã tắt đăng nhập bằng Face ID",
      isSuccess: value,
    );
  }

  Future<void> _showSavedAccountsSheet() async {
    var accounts = await CredentialStorageService.getSavedAccounts();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: LiquidGlassBox(
            borderRadius: 28,
            blur: 28,
            opacity: 0.18,
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Tài khoản đã ghi nhớ",
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  "Danh sách Gmail / tài khoản được lưu cho đăng nhập nhanh & Face ID.",
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12.5),
                ),
                const SizedBox(height: 14),
                if (accounts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text(
                        "Chưa có tài khoản nào được lưu",
                        style: TextStyle(color: Colors.white60),
                      ),
                    ),
                  )
                else
                  ...accounts.map((acc) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: Colors.white.withValues(alpha: 0.14),
                                backgroundImage:
                                    acc.avatarUrl.isNotEmpty ? NetworkImage(acc.avatarUrl) : null,
                                child: acc.avatarUrl.isEmpty
                                    ? const Icon(Icons.person_rounded, color: Colors.white, size: 18)
                                    : null,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      acc.email,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    Text(
                                      "${acc.isGoogle ? 'Google' : 'Email'} • ${acc.hasPassword ? 'Có MK' : 'Chỉ phiên'} • ${acc.biometricEnabled ? 'Face ID' : 'Tắt Face ID'}",
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.58),
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () async {
                                  await CredentialStorageService.removeAccount(acc.email);
                                  accounts = await CredentialStorageService.getSavedAccounts();
                                  setSheetState(() {});
                                  _loadSecurityPreferences();
                                },
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: Color(0xFFFDA4AF),
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showServerUrlDialog() {
    final ctrl = TextEditingController(text: Constants.baseUrl);
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'ServerUrl',
      barrierColor: Colors.black54,
      pageBuilder: (dialogCtx, _, __) => Center(
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: LiquidGlassBox(
              borderRadius: 28,
              blur: 28,
              opacity: 0.18,
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Địa chỉ Backend Server",
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  LiquidGlassTextField(
                    controller: ctrl,
                    hintText: "http://127.0.0.1:8000",
                    prefixIcon: Icons.dns_rounded,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: LiquidGlassButton(
                          borderRadius: 14,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          opacity: 0.10,
                          onTap: () => Navigator.pop(dialogCtx),
                          child: const Text("Hủy", style: TextStyle(color: Colors.white70)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: LiquidGlassButton(
                          borderRadius: 14,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          tint: const Color(0xFF38BDF8),
                          opacity: 0.34,
                          onTap: () async {
                            await Constants.updateBaseUrl(ctrl.text);
                            if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            if (mounted) {
                              showLiquidGlassSnackBar(
                                context,
                                "Đã cập nhật: ${Constants.baseUrl}",
                                isSuccess: true,
                              );
                            }
                          },
                          child: const Text(
                            "Lưu",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _confirmLogout() {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'ConfirmLogout',
      barrierColor: Colors.black54,
      pageBuilder: (dialogCtx, _, __) => Center(
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: LiquidGlassBox(
              borderRadius: 28,
              blur: 28,
              opacity: 0.18,
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.logout_rounded, color: Color(0xFFFB7185), size: 36),
                  const SizedBox(height: 12),
                  Text(
                    widget.tr('logout'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.tr('confirm_logout'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 13.5),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: LiquidGlassButton(
                          borderRadius: 16,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          opacity: 0.10,
                          onTap: () => Navigator.pop(dialogCtx),
                          child: Text(widget.tr('cancel'), style: const TextStyle(color: Colors.white70)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: LiquidGlassButton(
                          borderRadius: 16,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          tint: const Color(0xFFFB7185),
                          opacity: 0.34,
                          onTap: () async {
                            Navigator.pop(dialogCtx);
                            await AuthService.logout();
                            if (!mounted) return;
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(builder: (_) => const LoginScreen()),
                              (_) => false,
                            );
                          },
                          child: Text(
                            widget.tr('logout'),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String title) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 10, top: 18),
        child: Text(
          title,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.52),
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 115),
      children: [
        Text(
          widget.tr('settings_title'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 16),
        LiquidGlassBox(
          borderRadius: 24,
          tint: const Color(0xFF38BDF8),
          opacity: 0.16,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: Colors.white.withValues(alpha: 0.14),
                backgroundImage:
                    widget.userAvatar.isNotEmpty ? NetworkImage(widget.userAvatar) : null,
                child: widget.userAvatar.isEmpty
                    ? const Icon(Icons.person_rounded, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.userName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      widget.userEmail,
                      style: const TextStyle(color: Colors.white60, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _sectionLabel(widget.tr('security')),
        LiquidGlassBox(
          borderRadius: 20,
          opacity: 0.12,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.face_retouching_natural_rounded, color: Color(0xFF38BDF8)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Đăng nhập bằng Face ID",
                      style: TextStyle(color: Colors.white, fontSize: 15),
                    ),
                    Text(
                      BiometricService.isLinuxDesktop
                          ? "Bật mở khóa nhanh (hỗ trợ mô phỏng trên Linux)"
                          : "Mở khóa nhanh bằng Face ID / Sinh trắc học",
                      style: const TextStyle(color: Colors.white54, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              CupertinoSwitch(
                value: _faceIdEnabled,
                activeTrackColor: const Color(0xFF38BDF8),
                onChanged: _toggleFaceId,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: widget.onSetPasswordTap,
          child: const LiquidGlassBox(
            borderRadius: 20,
            opacity: 0.12,
            padding: EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.key_rounded, color: Color(0xFF38BDF8)),
                SizedBox(width: 14),
                Expanded(
                  child: Text(
                    "Đặt / Đổi mật khẩu đã lưu",
                    style: TextStyle(color: Colors.white, fontSize: 15),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Colors.white54),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: _showSavedAccountsSheet,
          child: LiquidGlassBox(
            borderRadius: 20,
            opacity: 0.12,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.manage_accounts_rounded, color: Color(0xFF34D399)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Tài khoản đã ghi nhớ",
                        style: TextStyle(color: Colors.white, fontSize: 15),
                      ),
                      Text(
                        "$_savedAccountCount tài khoản được lưu trên thiết bị này",
                        style: const TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white54),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: _showServerUrlDialog,
          child: LiquidGlassBox(
            borderRadius: 20,
            opacity: 0.12,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.dns_rounded, color: Color(0xFF818CF8)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Backend Server URL",
                        style: TextStyle(color: Colors.white, fontSize: 15),
                      ),
                      Text(
                        Constants.baseUrl,
                        style: const TextStyle(color: Colors.white54, fontSize: 12),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white54),
              ],
            ),
          ),
        ),
        _sectionLabel(widget.tr('general')),
        GestureDetector(
          onTap: _showVoicePickerSheet,
          child: LiquidGlassBox(
            borderRadius: 20,
            opacity: 0.12,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.record_voice_over_rounded, color: Color(0xFF38BDF8)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Giọng nói Trợ lý AI",
                        style: TextStyle(color: Colors.white, fontSize: 15),
                      ),
                      Text(
                        VoiceService.getOptionById(_selectedVoiceId).label,
                        style: const TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white54),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        LiquidGlassBox(
          borderRadius: 20,
          opacity: 0.12,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.notifications_rounded, color: Color(0xFF38BDF8)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  widget.tr('push_notif'),
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
              ),
              CupertinoSwitch(
                value: _notifEnabled,
                activeTrackColor: const Color(0xFF38BDF8),
                onChanged: (v) => setState(() => _notifEnabled = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        LiquidGlassBox(
          borderRadius: 20,
          opacity: 0.12,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.language_rounded, color: Color(0xFF34D399)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  widget.tr('language'),
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
              ),
              Row(
                children: ['vi', 'en'].map((code) {
                  final selected = widget.lang == code;
                  return GestureDetector(
                    onTap: () => widget.onLanguageChanged(code),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: selected
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                            : Colors.white.withValues(alpha: 0.08),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFF38BDF8)
                              : Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Text(
                        code.toUpperCase(),
                        style: TextStyle(
                          color: selected ? Colors.white : Colors.white60,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        LiquidGlassBox(
          borderRadius: 20,
          opacity: 0.12,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.dark_mode_rounded, color: Color(0xFFFBBF24)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  widget.tr('theme'),
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
              ),
              CupertinoSwitch(
                value: widget.isDarkMode,
                activeTrackColor: const Color(0xFF38BDF8),
                onChanged: widget.onThemeChanged,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        LiquidGlassButton(
          tint: const Color(0xFFFB7185),
          opacity: 0.26,
          onTap: _confirmLogout,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.logout_rounded, color: Colors.white, size: 19),
              const SizedBox(width: 8),
              Text(
                widget.tr('logout'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
