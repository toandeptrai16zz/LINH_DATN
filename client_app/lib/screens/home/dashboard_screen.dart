import 'dart:async';
import 'dart:io' show Platform;
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../device/ac_control_sheet.dart';
import '../device/activity_log_screen.dart';
import '../device/home_members_screen.dart';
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
  final TextEditingController _aiTextController = TextEditingController();
  bool _isListening = false;
  bool _isWakeListening = false;
  bool _showAiPanel = false;
  bool _wakeWordEnabled = true;
  String _assistantName = "Nova";
  String _spokenText = "";
  String _aiReply = "";
  bool _isProcessingAI = false;
  String _targetLocaleId = "vi-VN";
  bool _speechInitialized = false;
  Timer? _wakeRestartTimer;
  Timer? _wakeDebounceTimer;
  String _pendingWakeCommand = "";
  bool _wakeHitPending = false;
  int _speechSessionGen = 0;

  bool get _supportsSpeechPlatform => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  @override
  void initState() {
    super.initState();
    _speech = stt.SpeechToText();
    _loadAssistantPrefs();
    _loadUserInfo();
  }

  @override
  void dispose() {
    _wakeRestartTimer?.cancel();
    _wakeDebounceTimer?.cancel();
    _aiTextController.dispose();
    try {
      _speech.stop();
    } catch (_) {}
    super.dispose();
  }

  Future<void> _loadAssistantPrefs() async {
    final name = await VoiceService.getAssistantName();
    final wake = await VoiceService.getWakeWordEnabled();
    if (!mounted) return;
    setState(() {
      _assistantName = name;
      _wakeWordEnabled = wake;
    });
    await _initSpeech();
    if (_wakeWordEnabled && _supportsSpeechPlatform && _speechInitialized) {
      _scheduleWakeWordRestart(delayMs: 800);
    }
  }

  Future<void> _updateAssistantName(String newName) async {
    final cleaned = newName.trim();
    if (cleaned.isEmpty) return;
    await VoiceService.setAssistantName(cleaned);
    if (!mounted) return;
    setState(() => _assistantName = cleaned);
    showLiquidGlassSnackBar(
      context,
      'Đã đổi tên trợ lý thành "$cleaned" — thử gọi "Hey $cleaned" nhé!',
      isSuccess: true,
    );
  }

  Future<void> _toggleWakeWord(bool enabled) async {
    await VoiceService.setWakeWordEnabled(enabled);
    if (!mounted) return;
    setState(() => _wakeWordEnabled = enabled);
    if (enabled) {
      if (!_speechInitialized) await _initSpeech();
      if (_speechInitialized && _supportsSpeechPlatform) {
        _scheduleWakeWordRestart(delayMs: 300);
        showLiquidGlassSnackBar(
          context,
          'Đã bật gọi rảnh tay: chỉ cần nói "Hey $_assistantName"',
          isSuccess: true,
        );
      } else {
        showLiquidGlassSnackBar(
          context,
          'Đã bật "Hey $_assistantName" (hoạt động tự động trên iPhone / Android)',
        );
      }
    } else {
      _wakeRestartTimer?.cancel();
      if (_isWakeListening) {
        try {
          await _speech.stop();
        } catch (_) {}
        if (mounted) setState(() => _isWakeListening = false);
      }
      showLiquidGlassSnackBar(context, 'Đã tắt gọi rảnh tay');
    }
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
    if (!_supportsSpeechPlatform) return;
    try {
      _speechInitialized = await _speech.initialize(
        debugLogging: false,
        onStatus: (val) {
          if (val == 'done' || val == 'notListening') {
            if (_wakeHitPending) {
              _wakeDebounceTimer?.cancel();
              final pending = _pendingWakeCommand;
              _wakeHitPending = false;
              _pendingWakeCommand = "";
              _commitWakeWordTrigger(pending);
              return;
            }
            if (_isListening) {
              final captured = _spokenText.trim();
              if (mounted) setState(() => _isListening = false);
              if (captured.isNotEmpty && !_isProcessingAI) {
                _processVoiceCommand(captured);
              } else if (_wakeWordEnabled && !_isProcessingAI && !VoiceService.isSpeaking) {
                _scheduleWakeWordRestart(delayMs: 550);
              }
            } else if (_isWakeListening) {
              if (mounted) setState(() => _isWakeListening = false);
              if (_wakeWordEnabled && !_isProcessingAI && !VoiceService.isSpeaking) {
                _scheduleWakeWordRestart(delayMs: 550);
              }
            }
          }
        },
        onError: (_) {
          _wakeDebounceTimer?.cancel();
          _wakeHitPending = false;
          _pendingWakeCommand = "";
          if (mounted) {
            setState(() {
              _isListening = false;
              _isWakeListening = false;
            });
          }
          if (_wakeWordEnabled && !_isProcessingAI && !VoiceService.isSpeaking) {
            _scheduleWakeWordRestart(delayMs: 1200);
          }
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

  void _scheduleWakeWordRestart({int delayMs = 600}) {
    _wakeRestartTimer?.cancel();
    if (!_wakeWordEnabled || !_supportsSpeechPlatform || !_speechInitialized) return;
    _wakeRestartTimer = Timer(Duration(milliseconds: delayMs), () {
      if (!mounted ||
          !_wakeWordEnabled ||
          _isListening ||
          _isProcessingAI ||
          VoiceService.isSpeaking) {
        return;
      }
      _startWakeWordListening();
    });
  }

  Future<void> _startWakeWordListening() async {
    if (!_supportsSpeechPlatform ||
        !_speechInitialized ||
        _isListening ||
        _isWakeListening ||
        _isProcessingAI ||
        VoiceService.isSpeaking) {
      return;
    }
    final myGen = ++_speechSessionGen;
    _wakeHitPending = false;
    _pendingWakeCommand = "";
    _wakeDebounceTimer?.cancel();

    try {
      if (mounted) setState(() => _isWakeListening = true);
      await _speech.listen(
        onResult: (val) {
          if (myGen != _speechSessionGen || !_isWakeListening || !mounted) return;
          final hit = VoiceService.matchWakeWord(val.recognizedWords, _assistantName);
          if (!hit.triggered) return;

          if (!_wakeHitPending) {
            _wakeHitPending = true;
            HapticFeedback.mediumImpact();
          }
          _pendingWakeCommand = hit.remainingCommand;
          final hasCmd = hit.remainingCommand.trim().isNotEmpty;

          if (mounted) {
            setState(() {
              _showAiPanel = true;
              _spokenText = hasCmd ? hit.remainingCommand : "";
              if (!hasCmd) {
                _aiReply = "$_assistantName đang nghe, bạn cứ nói đi...";
              }
            });
          }

          // Giữ NGUYÊN 1 luồng mic duy nhất (không tắt/mở lại gây mất chữ đầu):
          // - Đã có câu lệnh sau "Hey Nova": chờ 900ms im lặng rồi gửi luôn
          // - Mới gọi "Hey Nova" chưa nói tiếp: chờ tối đa 4.5s trên cùng luồng mic
          _wakeDebounceTimer?.cancel();
          if (val.finalResult && hasCmd) {
            final pending = _pendingWakeCommand;
            _wakeHitPending = false;
            _pendingWakeCommand = "";
            _commitWakeWordTrigger(pending);
          } else {
            _wakeDebounceTimer = Timer(
              Duration(milliseconds: hasCmd ? 900 : 4500),
              () {
                if (myGen != _speechSessionGen || !mounted || !_wakeHitPending) return;
                final pending = _pendingWakeCommand;
                _wakeHitPending = false;
                _pendingWakeCommand = "";
                _commitWakeWordTrigger(pending);
              },
            );
          }
        },
        localeId: _targetLocaleId,
        onDevice: false,
        listenMode: stt.ListenMode.dictation,
        pauseFor: const Duration(seconds: 6),
        listenFor: const Duration(seconds: 55),
        partialResults: true,
        cancelOnError: true,
      );
    } catch (_) {
      if (myGen == _speechSessionGen && mounted) {
        setState(() => _isWakeListening = false);
      }
    }
  }

  Future<void> _commitWakeWordTrigger(String inlineCommand) async {
    _wakeRestartTimer?.cancel();
    _wakeDebounceTimer?.cancel();
    _speechSessionGen++;

    if (mounted) {
      setState(() {
        _isWakeListening = false;
        _showAiPanel = true;
      });
    }
    try {
      await _speech.stop();
    } catch (_) {}
    if (!mounted) return;

    final trimmed = inlineCommand.trim();
    if (trimmed.isNotEmpty) {
      await _processVoiceCommand(trimmed);
    } else if (_wakeWordEnabled) {
      // Hết 4.5s không nói gì thêm -> quay lại trạng thái chờ nhẹ nhàng
      _scheduleWakeWordRestart(delayMs: 350);
    }
  }

  Future<void> _startActiveListening({bool isFollowUp = false}) async {
    _wakeRestartTimer?.cancel();
    _wakeDebounceTimer?.cancel();
    _wakeHitPending = false;
    _pendingWakeCommand = "";
    await VoiceService.stop();

    final myGen = ++_speechSessionGen;
    if (_isWakeListening || _isListening) {
      try {
        await _speech.stop();
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 160));
    }

    if (!_speechInitialized) await _initSpeech();
    if (!_speechInitialized || !mounted || myGen != _speechSessionGen) {
      if (mounted) setState(() => _showAiPanel = true);
      return;
    }

    setState(() {
      _showAiPanel = true;
      _isWakeListening = false;
      _isListening = true;
      _spokenText = "";
    });

    try {
      await _speech.listen(
        onResult: (val) {
          if (myGen != _speechSessionGen || !mounted) return;
          setState(() => _spokenText = val.recognizedWords);
        },
        localeId: _targetLocaleId,
        onDevice: false,
        listenMode: stt.ListenMode.dictation,
        pauseFor: Duration(milliseconds: isFollowUp ? 1400 : 1800),
        listenFor: const Duration(seconds: 25),
        partialResults: true,
        cancelOnError: true,
      );
    } catch (_) {
      if (myGen == _speechSessionGen && mounted) {
        setState(() => _isListening = false);
      }
    }
  }

  Future<void> _toggleActiveListening() async {
    if (_isListening) {
      final captured = _spokenText.trim();
      _speechSessionGen++;
      if (mounted) setState(() => _isListening = false);
      try {
        await _speech.stop();
      } catch (_) {}
      if (captured.isNotEmpty && !_isProcessingAI) {
        await _processVoiceCommand(captured);
      }
    } else {
      await _startActiveListening();
    }
  }

  Future<void> _processVoiceCommand(String text) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return;

    _wakeRestartTimer?.cancel();
    _wakeDebounceTimer?.cancel();
    _wakeHitPending = false;
    _pendingWakeCommand = "";
    _speechSessionGen++;

    if (_isWakeListening || _isListening) {
      try {
        await _speech.stop();
      } catch (_) {}
    }

    setState(() {
      _showAiPanel = true;
      _isListening = false;
      _isWakeListening = false;
      _isProcessingAI = true;
      _aiReply = "$_assistantName đang nghĩ...";
      _spokenText = cleaned;
    });

    final selectedVoice = await VoiceService.getSelectedVoice();
    final result = await ApiService.sendVoiceCommand(
      cleaned,
      assistantName: _assistantName,
      sessionId: _userEmail.isNotEmpty ? _userEmail : 'default',
      voice: selectedVoice,
    );
    if (!mounted) return;

    if (result != null && result.containsKey('reply')) {
      final replyText = result['reply'].toString();
      setState(() {
        _aiReply = replyText;
        _isProcessingAI = false;
      });
      await VoiceService.speak(replyText, overrideVoice: selectedVoice);
    } else {
      setState(() {
        _aiReply = "Xin lỗi, $_assistantName tạm thời chưa kết nối được máy chủ.";
        _isProcessingAI = false;
      });
    }

    if (!mounted) return;
    // Nếu người dùng vẫn mở khung trò chuyện -> tự nghe tiếp lượt kế tiếp để đối đáp liên tục
    if (_showAiPanel && _supportsSpeechPlatform && _speechInitialized) {
      await Future.delayed(const Duration(milliseconds: 380));
      if (mounted && _showAiPanel && !_isProcessingAI && !VoiceService.isSpeaking) {
        await _startActiveListening(isFollowUp: true);
      }
    } else if (_wakeWordEnabled) {
      _scheduleWakeWordRestart(delayMs: 550);
    }
  }

  void _openAssistantPanel() {
    setState(() => _showAiPanel = !_showAiPanel);
    if (_showAiPanel && _supportsSpeechPlatform && !_isListening && !_isProcessingAI) {
      _startActiveListening();
    }
  }

  Widget _buildAssistantPanel() {
    final quickPrompts = [
      "Mấy giờ rồi?",
      "Thời tiết ngoài trời?",
      "Bật đèn phòng khách",
      "Tắt hết đèn",
    ];
    return Container(
      color: Colors.transparent,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 94),
      child: LiquidGlassBox(
        borderRadius: 26,
        blur: 18,
        tint: _isListening ? const Color(0xFFA855F7) : const Color(0xFF38BDF8),
        opacity: 0.18,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isListening
                        ? const Color(0xFFEC4899)
                        : _isProcessingAI
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFF34D399),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _isListening
                        ? "$_assistantName đang nghe..."
                        : _isProcessingAI
                            ? "$_assistantName đang trả lời..."
                            : "Trợ lý $_assistantName",
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: _toggleActiveListening,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: (_isListening ? const Color(0xFFEC4899) : const Color(0xFF38BDF8))
                          .withValues(alpha: 0.28),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                          color: Colors.white,
                          size: 15,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _isListening ? "Xong" : "Nói",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () async {
                    await ApiService.resetAiChat(
                      sessionId: _userEmail.isNotEmpty ? _userEmail : 'default',
                    );
                    if (!mounted) return;
                    setState(() {
                      _spokenText = "";
                      _aiReply = "Đã làm mới cuộc trò chuyện rồi nha!";
                    });
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.refresh_rounded, color: Colors.white60, size: 19),
                  ),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () {
                    VoiceService.stop();
                    _speechSessionGen++;
                    try {
                      _speech.stop();
                    } catch (_) {}
                    setState(() {
                      _showAiPanel = false;
                      _isListening = false;
                      _aiReply = "";
                      _spokenText = "";
                    });
                    if (_wakeWordEnabled) _scheduleWakeWordRestart(delayMs: 500);
                  },
                  child: const Icon(Icons.close_rounded, color: Colors.white60, size: 20),
                ),
              ],
            ),
            if (_spokenText.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  "Bạn: \"$_spokenText\"",
                  style: GoogleFonts.outfit(
                    color: Colors.white70,
                    fontStyle: FontStyle.italic,
                    fontSize: 13.5,
                  ),
                ),
              ),
            if (_aiReply.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  "$_assistantName: $_aiReply",
                  style: GoogleFonts.outfit(
                    color: const Color(0xFF7DD3FC),
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            SizedBox(
              height: 30,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: quickPrompts.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, idx) => GestureDetector(
                  onTap: () => _processVoiceCommand(quickPrompts[idx]),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: Colors.white.withValues(alpha: 0.10),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                    ),
                    child: Text(
                      quickPrompts[idx],
                      style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: LiquidGlassTextField(
                    controller: _aiTextController,
                    hintText: 'Nhắn hoặc gọi "Hey $_assistantName"...',
                    prefixIcon: Icons.auto_awesome_rounded,
                  ),
                ),
                const SizedBox(width: 8),
                LiquidGlassButton(
                  borderRadius: 16,
                  padding: const EdgeInsets.all(14),
                  tint: const Color(0xFF38BDF8),
                  opacity: 0.34,
                  onTap: () {
                    final msg = _aiTextController.text.trim();
                    if (msg.isNotEmpty) {
                      _aiTextController.clear();
                      _processVoiceCommand(msg);
                    }
                  },
                  child: const Icon(Icons.send_rounded, color: Colors.white, size: 19),
                ),
              ],
            ),
          ],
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
        assistantName: _assistantName,
        wakeWordEnabled: _wakeWordEnabled,
        isWakeListening: _isWakeListening,
        onAssistantPillTap: _openAssistantPanel,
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
        assistantName: _assistantName,
        wakeWordEnabled: _wakeWordEnabled,
        onAssistantNameChanged: _updateAssistantName,
        onWakeWordChanged: _toggleWakeWord,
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
                onTap: _openAssistantPanel,
                onLongPress: _toggleActiveListening,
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
                    _isProcessingAI
                        ? Icons.hourglass_top_rounded
                        : (_isListening ? Icons.graphic_eq_rounded : Icons.mic_rounded),
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomSheet: (_showAiPanel || _aiReply.isNotEmpty || _spokenText.isNotEmpty)
          ? _buildAssistantPanel()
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
  final String assistantName;
  final bool wakeWordEnabled;
  final bool isWakeListening;
  final VoidCallback onAssistantPillTap;

  const _HomeTab({
    required this.lang,
    required this.tr,
    required this.theme,
    required this.userName,
    required this.userAvatar,
    required this.assistantName,
    required this.wakeWordEnabled,
    required this.isWakeListening,
    required this.onAssistantPillTap,
  });
  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  bool isLoading = true;
  int _secretTapCount = 0;
  DateTime? _lastSecretTapAt;
  String currentTemp = "--";
  String currentHum = "--";
  double pzemVoltage = 0.0;
  double pzemCurrent = 0.0;
  double pzemPower = 0.0;
  double pzemEnergy = 0.0;
  double pzemFreq = 50.0;
  double pzemPf = 0.0;
  bool pzemOnline = false;
  Map<String, JsonMap> livePowerByDevice = {};
  StreamSubscription? _wsSubscription;
  List<JsonMap> devices = [];
  List<JsonMap> pendingInvites = [];

  void _applyPowerPayload(Map<dynamic, dynamic> raw) {
    final v = (raw['voltage'] as num?)?.toDouble() ?? 0.0;
    final i = (raw['current'] as num?)?.toDouble() ?? 0.0;
    final p = (raw['power'] as num?)?.toDouble() ?? 0.0;
    final e = (raw['energy'] as num?)?.toDouble() ?? 0.0;
    final f = (raw['frequency'] as num?)?.toDouble() ?? 50.0;
    final pf = (raw['pf'] as num?)?.toDouble() ?? 0.0;
    final perDevRaw = raw['per_device'];
    final nextMap = <String, JsonMap>{};
    if (perDevRaw is Map) {
      perDevRaw.forEach((k, val) {
        if (val is Map) {
          nextMap[k.toString()] = JsonMap.from(val);
        }
      });
    }
    pzemVoltage = v;
    pzemCurrent = i;
    pzemPower = p;
    pzemEnergy = e;
    pzemFreq = f;
    pzemPf = pf;
    pzemOnline = v > 10.0;
    if (nextMap.isNotEmpty) {
      livePowerByDevice = nextMap;
    }
  }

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
    ws.connect(forceReconnect: true);
    _wsSubscription = ws.stream.listen((payload) {
      if (!mounted) return;
      final event = payload['event'] ?? payload['type'] ?? 'unknown';
      final data = payload['data'] ?? payload;

      if (event == 'sensor') {
        setState(() {
          currentTemp = data['temperature']?.toString() ?? currentTemp;
          currentHum = data['humidity']?.toString() ?? currentHum;
        });
      } else if (event == 'power' && data is Map) {
        setState(() => _applyPowerPayload(data));
      } else if (event == 'device_update') {
        final idx = devices.indexWhere((d) => d['device_id'] == data['device_id']);
        if (idx != -1 && data is Map) {
          setState(() {
            devices[idx]['status'] = data['status'] as bool? ?? devices[idx]['status'];
            for (final key in ['temperature', 'value', 'ac_mode', 'fan_speed', 'swing', 'ir_config', 'ac_present', 'hw_fault']) {
              if (data.containsKey(key) && data[key] != null) {
                devices[idx][key] = data[key];
              }
            }
          });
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
      } else if (event == 'share_invite' || event == 'share_updated' || event == 'share_revoked') {
        _loadAllDevices();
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
        final pwr = data['power'];
        if (pwr is Map && pwr.isNotEmpty) {
          _applyPowerPayload(pwr);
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
    final results = await Future.wait([
      ApiService.getAllDevices(),
      ApiService.getSensorData(),
      ApiService.getPendingShareInvites(),
      ApiService.getLatestPower(),
    ]);
    if (!mounted) return;
    final allDevices = results[0] as List<JsonMap>;
    final sensorData = results[1] as JsonMap?;
    final invites = results[2] as List<JsonMap>;
    final powerData = results[3] as JsonMap?;

    setState(() {
      devices = allDevices;
      pendingInvites = invites;
      if (sensorData != null) {
        currentTemp = sensorData['temperature']?.toString() ?? "--";
        currentHum = sensorData['humidity']?.toString() ?? "--";
      }
      if (powerData != null) {
        _applyPowerPayload(powerData);
      }
      isLoading = false;
    });
  }

  Future<void> _respondInvite(String shareId, bool accept) async {
    final res = await ApiService.respondToShareInvite(shareId, accept);
    if (!mounted) return;
    showLiquidGlassSnackBar(
      context,
      res['message']?.toString() ?? '',
      isSuccess: res['success'] == true,
      isError: res['success'] != true,
    );
    _loadAllDevices();
  }

  Future<void> _toggleDevice(String deviceId, bool newState) async {
    final idx = devices.indexWhere((d) => d['device_id'] == deviceId);
    if (idx == -1) return;
    if ((devices[idx]['access_role'] ?? 'owner') == 'view') {
      showLiquidGlassSnackBar(
        context,
        "Bạn chỉ có quyền XEM thiết bị này, không thể điều khiển.",
        isError: true,
      );
      return;
    }
    setState(() => devices[idx]['status'] = newState);
    final res = await ApiService.toggleDeviceDetailed(deviceId, newState);
    if (!mounted) return;
    if (res['success'] == true) {
      if (res['data'] is Map) {
        setState(() => devices[idx].addAll(JsonMap.from(res['data'] as Map)));
      }
    } else {
      setState(() => devices[idx]['status'] = !newState);
      showLiquidGlassSnackBar(
        context,
        res['message']?.toString() ?? "Không thể gửi lệnh điều khiển!",
        isError: true,
      );
    }
  }

  void _openAcControlSheet(JsonMap device) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => AcControlSheet(
        device: device,
        indoorTemp: currentTemp,
        indoorHum: currentHum,
        onUpdated: (updated) {
          if (!mounted) return;
          final idx = devices.indexWhere((d) => d['device_id'] == updated['device_id']);
          if (idx != -1) {
            setState(() => devices[idx].addAll(updated));
          }
        },
      ),
    );
  }

  String _acModeLabel(String? mode) => switch (mode) {
        'dry' => 'Hút ẩm',
        'fan' => 'Quạt gió',
        'heat' => 'Sưởi ấm',
        'auto' => 'Tự động',
        _ => 'Làm lạnh',
      };

  Future<void> _runScene(String sceneId) async {
    HapticFeedback.mediumImpact();
    final res = await ApiService.runQuickScene(sceneId);
    if (!mounted) return;
    showLiquidGlassSnackBar(
      context,
      res['message']?.toString() ?? '',
      isSuccess: res['success'] == true,
      isError: res['success'] != true,
    );
    if (res['success'] == true) {
      _loadAllDevices();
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
    final isAc = (device['type']?.toString().toLowerCase() ?? '') == 'ac';
    final accessRole = device['access_role']?.toString() ?? 'owner';
    final canManage = accessRole == 'owner' || accessRole == 'admin';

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
              if (isAc) ...[
                LiquidGlassButton(
                  borderRadius: 16,
                  opacity: 0.24,
                  tint: const Color(0xFF22D3EE),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openAcControlSheet(device);
                  },
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.thermostat_rounded, color: Colors.white, size: 19),
                      SizedBox(width: 8),
                      Text(
                        "Chỉnh nhiệt độ & Cấu hình IR",
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (canManage) ...[
                LiquidGlassButton(
                  borderRadius: 16,
                  opacity: 0.16,
                  tint: const Color(0xFF818CF8),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showEditDeviceDialog(device);
                  },
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.edit_rounded, color: Colors.white, size: 18),
                      SizedBox(width: 8),
                      Text("Sửa thông tin thiết bị", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              LiquidGlassButton(
                borderRadius: 16,
                opacity: 0.16,
                tint: const Color(0xFF38BDF8),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    CupertinoPageRoute(
                      builder: (_) => ShareDeviceScreen(
                        deviceId: id,
                        deviceName: name,
                        roomName: room,
                      ),
                    ),
                  );
                },
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.share_rounded, color: Colors.white, size: 19),
                    SizedBox(width: 8),
                    Text("Chia sẻ thiết bị qua Gmail", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              LiquidGlassButton(
                borderRadius: 16,
                opacity: 0.14,
                tint: const Color(0xFF34D399),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    CupertinoPageRoute(
                      builder: (_) => ActivityLogScreen(deviceId: id, deviceName: name),
                    ),
                  );
                },
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.history_rounded, color: Colors.white, size: 19),
                    SizedBox(width: 8),
                    Text("Xem nhật ký hoạt động", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              if (canManage) ...[
                const SizedBox(height: 10),
                LiquidGlassButton(
                  borderRadius: 16,
                  opacity: 0.22,
                  tint: const Color(0xFFFB7185),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final res = await ApiService.deleteDeviceDetailed(id);
                    if (!mounted) return;
                    if (res['success'] == true) {
                      setState(() => devices.removeWhere((d) => d['device_id'] == id));
                      showLiquidGlassSnackBar(context, "Đã xóa $name", isSuccess: true);
                    } else {
                      showLiquidGlassSnackBar(
                        context,
                        res['message']?.toString() ?? "Không thể xóa thiết bị",
                        isError: true,
                      );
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
            ],
          ),
        ),
      ),
    );
  }

  void _showEditDeviceDialog(JsonMap device) {
    final id = device['device_id']?.toString() ?? '';
    final nameCtrl = TextEditingController(text: device['name']?.toString() ?? '');
    final roomCtrl = TextEditingController(text: device['room']?.toString() ?? 'Phòng Khách');
    String selectedType = device['type']?.toString() ?? 'light';
    if (selectedType == 'led') selectedType = 'light';
    final int? currentPin = (device['gpio_pin'] is num) ? (device['gpio_pin'] as num).toInt() : null;
    int? selectedGpioPin = currentPin;
    bool isInverted = device['is_inverted'] == true;
    List<Map<String, dynamic>> availablePins = [];
    bool pinsLoaded = false;
    final irCfg = device['ir_config'];
    String irProtocol = (irCfg is Map ? irCfg['protocol']?.toString() : null) ?? 'DAIKIN';
    final irNodeCtrl = TextEditingController(
      text: (irCfg is Map ? irCfg['ir_node_id']?.toString() : null) ?? 'esp_ir_1',
    );
    bool saving = false;

    const protocols = ['DAIKIN', 'PANASONIC', 'LG', 'SAMSUNG', 'MITSUBISHI', 'GREE', 'CASPER', 'COOLIX'];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          if (!pinsLoaded) {
            pinsLoaded = true;
            ApiService.getAvailablePins().then((pins) {
              if (sheetCtx.mounted) {
                setSheetState(() => availablePins = pins);
              }
            });
          }
          return Padding(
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
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    "Sửa thiết bị ($id)",
                    style: const TextStyle(color: Colors.white, fontSize: 18.5, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  LiquidGlassTextField(
                    controller: nameCtrl,
                    hintText: "Tên thiết bị",
                    prefixIcon: Icons.label_outline_rounded,
                  ),
                  const SizedBox(height: 10),
                  LiquidGlassTextField(
                    controller: roomCtrl,
                    hintText: "Phòng",
                    prefixIcon: Icons.meeting_room_outlined,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ('light', 'Đèn', Icons.lightbulb_rounded),
                      ('fan', 'Quạt', Icons.mode_fan_off_rounded),
                      ('ac', 'Điều hòa', Icons.ac_unit_rounded),
                      ('door', 'Cửa', Icons.lock_rounded),
                    ].map((item) {
                      final active = selectedType == item.$1;
                      return GestureDetector(
                        onTap: () => setSheetState(() => selectedType = item.$1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: active
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                                : Colors.white.withValues(alpha: 0.08),
                            border: Border.all(
                              color: active ? const Color(0xFF38BDF8) : Colors.white.withValues(alpha: 0.16),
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
                  if (selectedType == 'ac') ...[
                    const SizedBox(height: 12),
                    Text(
                      "Hãng điều hòa (Node IR)",
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: protocols.map((p) {
                        final sel = irProtocol == p;
                        return GestureDetector(
                          onTap: () => setSheetState(() => irProtocol = p),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color: sel
                                  ? const Color(0xFF818CF8).withValues(alpha: 0.34)
                                  : Colors.white.withValues(alpha: 0.08),
                              border: Border.all(
                                color: sel ? const Color(0xFFA5B4FC) : Colors.white.withValues(alpha: 0.15),
                              ),
                            ),
                            child: Text(
                              p,
                              style: TextStyle(
                                color: sel ? Colors.white : Colors.white70,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    LiquidGlassTextField(
                      controller: irNodeCtrl,
                      hintText: "IR Node ID (vd: esp_ir_1)",
                      prefixIcon: Icons.router_rounded,
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    Text(
                      "Chân GPIO bo mạch LINHV3 (ESP32-S3)",
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: Colors.white.withValues(alpha: 0.08),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int?>(
                          value: availablePins.any((p) => (p['pin'] as num?)?.toInt() == selectedGpioPin)
                              ? selectedGpioPin
                              : null,
                          isExpanded: true,
                          dropdownColor: const Color(0xFF0F172A),
                          style: const TextStyle(color: Colors.white, fontSize: 13),
                          hint: const Text("Chưa gán chân GPIO", style: TextStyle(color: Colors.white54)),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text("Không gán (chỉ điều khiển ảo / topic riêng)"),
                            ),
                            ...availablePins.map((p) {
                              final pinNum = (p['pin'] as num).toInt();
                              final label = p['label']?.toString() ?? 'GPIO $pinNum';
                              final isUsed = p['is_used'] == true && pinNum != currentPin;
                              return DropdownMenuItem<int?>(
                                value: pinNum,
                                enabled: !isUsed,
                                child: Text(
                                  isUsed ? "$label (Đã dùng)" : label,
                                  style: TextStyle(color: isUsed ? Colors.white38 : Colors.white),
                                ),
                              );
                            }),
                          ],
                          onChanged: (val) => setSheetState(() => selectedGpioPin = val),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Relay kích mức thấp (Active Low)",
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5),
                        ),
                        Switch(
                          value: isInverted,
                          activeThumbColor: const Color(0xFF38BDF8),
                          onChanged: (v) => setSheetState(() => isInverted = v),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  LiquidGlassButton(
                    tint: const Color(0xFF38BDF8),
                    opacity: 0.34,
                    isLoading: saving,
                    onTap: () async {
                      if (nameCtrl.text.trim().isEmpty) return;
                      setSheetState(() => saving = true);
                      final payload = <String, dynamic>{
                        "name": nameCtrl.text.trim(),
                        "room": roomCtrl.text.trim().isEmpty ? "Phòng Khách" : roomCtrl.text.trim(),
                        "type": selectedType,
                        if (selectedType != 'ac') "gpio_pin": selectedGpioPin,
                        if (selectedType != 'ac') "is_inverted": isInverted,
                        if (selectedType == 'ac') "ir_protocol": irProtocol,
                        if (selectedType == 'ac') "ir_node_id": irNodeCtrl.text.trim(),
                      };
                      final res = await ApiService.updateDeviceDetailed(id, payload);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (!mounted) return;
                      showLiquidGlassSnackBar(
                        context,
                        res['message']?.toString() ?? '',
                        isSuccess: res['success'] == true,
                        isError: res['success'] != true,
                      );
                      if (res['success'] == true) _loadAllDevices();
                    },
                    child: const Text(
                      "Lưu thay đổi",
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        },
      ),
    );
  }

  void _showAddDeviceDialog() {
    final nameCtrl = TextEditingController();
    final idCtrl = TextEditingController();
    final roomCtrl = TextEditingController(text: "Phòng Khách");
    final irNodeCtrl = TextEditingController(text: "esp_ir_1");
    String selectedType = "light";
    String selectedIrProtocol = "DAIKIN";
    int? selectedGpioPin;
    bool isInverted = false;
    List<Map<String, dynamic>> availablePins = [];
    bool pinsLoaded = false;
    bool saving = false;
    const protocols = ['DAIKIN', 'PANASONIC', 'LG', 'SAMSUNG', 'MITSUBISHI', 'GREE', 'CASPER', 'COOLIX'];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          if (!pinsLoaded) {
            pinsLoaded = true;
            ApiService.getAvailablePins().then((pins) {
              if (sheetCtx.mounted) {
                setSheetState(() => availablePins = pins);
              }
            });
          }
          return Padding(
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
            child: SingleChildScrollView(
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
                    hintText: "Tên thiết bị (vd: Điều hòa Phòng Khách)",
                    prefixIcon: Icons.label_outline_rounded,
                  ),
                  const SizedBox(height: 10),
                  LiquidGlassTextField(
                    controller: idCtrl,
                    hintText: "Device ID (vd: ac_1, led_3)",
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
                    runSpacing: 8,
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
                  if (selectedType == 'ac') ...[
                    const SizedBox(height: 12),
                    Text(
                      "Giao thức Hồng ngoại (IR Blaster Node)",
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 12.5),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: protocols.map((p) {
                        final sel = selectedIrProtocol == p;
                        return GestureDetector(
                          onTap: () => setSheetState(() => selectedIrProtocol = p),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color: sel
                                  ? const Color(0xFF818CF8).withValues(alpha: 0.35)
                                  : Colors.white.withValues(alpha: 0.08),
                              border: Border.all(
                                color: sel ? const Color(0xFFA5B4FC) : Colors.white.withValues(alpha: 0.16),
                              ),
                            ),
                            child: Text(
                              p,
                              style: TextStyle(
                                color: sel ? Colors.white : Colors.white70,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    LiquidGlassTextField(
                      controller: irNodeCtrl,
                      hintText: "IR Node ID (vd: esp_ir_1)",
                      prefixIcon: Icons.router_rounded,
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    Text(
                      "Chân GPIO bo mạch LINHV3 (ESP32-S3)",
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 12.5),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: Colors.white.withValues(alpha: 0.08),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int?>(
                          value: availablePins.any((p) => (p['pin'] as num?)?.toInt() == selectedGpioPin)
                              ? selectedGpioPin
                              : null,
                          isExpanded: true,
                          dropdownColor: const Color(0xFF0F172A),
                          style: const TextStyle(color: Colors.white, fontSize: 13),
                          hint: const Text("Chọn chân GPIO (tùy chọn)", style: TextStyle(color: Colors.white54)),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text("Không gán chân GPIO"),
                            ),
                            ...availablePins.map((p) {
                              final pinNum = (p['pin'] as num).toInt();
                              final label = p['label']?.toString() ?? 'GPIO $pinNum';
                              final isUsed = p['is_used'] == true;
                              return DropdownMenuItem<int?>(
                                value: pinNum,
                                enabled: !isUsed,
                                child: Text(
                                  isUsed ? "$label (Đã dùng)" : label,
                                  style: TextStyle(color: isUsed ? Colors.white38 : Colors.white),
                                ),
                              );
                            }),
                          ],
                          onChanged: (val) => setSheetState(() => selectedGpioPin = val),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Relay kích mức thấp (Active Low)",
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5),
                        ),
                        Switch(
                          value: isInverted,
                          activeThumbColor: const Color(0xFF38BDF8),
                          onChanged: (v) => setSheetState(() => isInverted = v),
                        ),
                      ],
                    ),
                  ],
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
                        if (selectedType != 'ac' && selectedGpioPin != null) "gpio_pin": selectedGpioPin,
                        if (selectedType != 'ac') "is_inverted": isInverted,
                        if (selectedType == 'ac') "temperature": 25,
                        if (selectedType == 'ac') "ir_protocol": selectedIrProtocol,
                        if (selectedType == 'ac') "ir_node_id": irNodeCtrl.text.trim(),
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
        );
        },
      ),
    );
  }

  void _handleSecretTestTap() {
    final now = DateTime.now();
    if (_lastSecretTapAt == null || now.difference(_lastSecretTapAt!).inMilliseconds > 2200) {
      _secretTapCount = 1;
    } else {
      _secretTapCount++;
    }
    _lastSecretTapAt = now;
    if (_secretTapCount >= 5) {
      _secretTapCount = 0;
      HapticFeedback.heavyImpact();
      _showHiddenRelayTestSheet();
    }
  }

  void _showHiddenRelayTestSheet() {
    double speedMs = 120;
    double durationS = 15;
    String activeMode = '';
    bool sending = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          Future<void> runMode(String mode) async {
            setSheetState(() {
              sending = true;
              activeMode = mode == 'stop' ? '' : mode;
            });
            HapticFeedback.mediumImpact();
            final res = await ApiService.triggerRelayTest(
              mode,
              speedMs: speedMs.round(),
              durationS: durationS.round(),
            );
            if (!sheetCtx.mounted) return;
            setSheetState(() => sending = false);
            if (!mounted) return;
            showLiquidGlassSnackBar(
              context,
              res['message']?.toString() ?? '',
              isSuccess: res['success'] == true && mode != 'stop',
              isError: res['success'] != true,
            );
          }

          Widget modeTile(String id, String title, String subtitle, IconData icon, Color tint) {
            final isSel = activeMode == id;
            return GestureDetector(
              onTap: sending ? null : () => runMode(id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: isSel ? tint.withValues(alpha: 0.30) : Colors.white.withValues(alpha: 0.08),
                  border: Border.all(
                    color: isSel ? tint : Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: tint.withValues(alpha: 0.22),
                      ),
                      child: Icon(icon, color: tint, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            subtitle,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.62),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      isSel ? Icons.graphic_eq_rounded : Icons.play_arrow_rounded,
                      color: isSel ? tint : Colors.white70,
                    ),
                  ],
                ),
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
            child: LiquidGlassBox(
              borderRadius: 30,
              blur: 30,
              opacity: 0.18,
              tint: const Color(0xFFF59E0B),
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.electric_bolt_rounded, color: Color(0xFFFBBF24), size: 24),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            "Test Ẩn Relay LINHV3",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          "${speedMs.round()}ms",
                          style: const TextStyle(
                            color: Color(0xFFFDE68A),
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    modeTile('combo', 'Combo tổng hợp', 'Tự chạy Đuổi → Sóng → Nháy chập → Loạn xạ', Icons.auto_awesome_rounded, const Color(0xFFF59E0B)),
                    const SizedBox(height: 8),
                    modeTile('chase', 'Đuổi nhau (K1 → K2 → K3)', 'Relay đóng đuổi qua lại liên tục', Icons.fast_forward_rounded, const Color(0xFF38BDF8)),
                    const SizedBox(height: 8),
                    modeTile('strobe', 'Nháy chập siêu tốc', 'Cả 3 kênh nhấp nháy tạch tạch liên hồi', Icons.flash_on_rounded, const Color(0xFFFB7185)),
                    const SizedBox(height: 8),
                    modeTile('wave', 'Sóng dồn 3 kênh', 'Bật nối tiếp rồi tắt cuốn chiếu', Icons.waves_rounded, const Color(0xFF34D399)),
                    const SizedBox(height: 8),
                    modeTile('random', 'Nhảy ngẫu nhiên', 'Đảo ngẫu nhiên 3 relay cực vui tai', Icons.shuffle_rounded, const Color(0xFFA78BFA)),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Tốc độ nhảy: ${speedMs.round()} ms",
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 12.5),
                        ),
                        Text(
                          "Chạy ${durationS.round()}s",
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 12.5),
                        ),
                      ],
                    ),
                    Slider(
                      value: speedMs,
                      min: 70,
                      max: 350,
                      divisions: 14,
                      activeColor: const Color(0xFFFBBF24),
                      inactiveColor: Colors.white24,
                      onChanged: (v) => setSheetState(() => speedMs = v),
                    ),
                    Slider(
                      value: durationS,
                      min: 5,
                      max: 45,
                      divisions: 8,
                      activeColor: const Color(0xFF38BDF8),
                      inactiveColor: Colors.white24,
                      onChanged: (v) => setSheetState(() => durationS = v),
                    ),
                    const SizedBox(height: 6),
                    LiquidGlassButton(
                      tint: const Color(0xFFFB7185),
                      opacity: 0.34,
                      borderRadius: 16,
                      isLoading: sending,
                      onTap: () => runMode('stop'),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.stop_circle_rounded, color: Colors.white, size: 19),
                          SizedBox(width: 8),
                          Text(
                            "DỪNG TEST & TẮT HẾT",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _handleSecretTestTap,
                    onLongPress: () {
                      HapticFeedback.heavyImpact();
                      _showHiddenRelayTestSheet();
                    },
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
                ),
                const SizedBox(width: 8),
                Row(
                  children: [
                    LiquidGlassButton(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(11),
                      tint: const Color(0xFFFBBF24),
                      opacity: 0.18,
                      onTap: () => Navigator.push(
                        context,
                        CupertinoPageRoute(builder: (_) => const HomeMembersScreen()),
                      ),
                      child: const Icon(Icons.groups_rounded, color: Color(0xFFFDE68A), size: 20),
                    ),
                    const SizedBox(width: 8),
                    LiquidGlassButton(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(11),
                      tint: const Color(0xFF34D399),
                      opacity: 0.18,
                      onTap: () => Navigator.push(
                        context,
                        CupertinoPageRoute(builder: (_) => const ActivityLogScreen()),
                      ),
                      child: const Icon(Icons.history_rounded, color: Color(0xFF6EE7B7), size: 20),
                    ),
                    const SizedBox(width: 8),
                    LiquidGlassButton(
                      borderRadius: 16,
                      padding: const EdgeInsets.all(11),
                      tint: const Color(0xFF22D3EE),
                      opacity: 0.18,
                      onTap: _showCameraStream,
                      child: const Icon(Icons.videocam_rounded, color: Color(0xFF67E8F9), size: 20),
                    ),
                    const SizedBox(width: 8),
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
            const SizedBox(height: 16),
            GestureDetector(
              onTap: widget.onAssistantPillTap,
              child: LiquidGlassBox(
                borderRadius: 18,
                blur: 14,
                tint: widget.wakeWordEnabled ? const Color(0xFF38BDF8) : Colors.white,
                opacity: widget.wakeWordEnabled ? 0.16 : 0.10,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.isWakeListening
                            ? const Color(0xFF34D399)
                            : widget.wakeWordEnabled
                                ? const Color(0xFF38BDF8)
                                : Colors.white38,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.wakeWordEnabled
                            ? 'Gọi "Hey ${widget.assistantName}" hoặc chạm để trò chuyện'
                            : 'Chạm để trò chuyện với ${widget.assistantName}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const Icon(Icons.auto_awesome_rounded, color: Color(0xFF7DD3FC), size: 17),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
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
            const SizedBox(height: 12),
            _buildPzemLiveCard(),
            if (pendingInvites.isNotEmpty) ...[
              const SizedBox(height: 16),
              ...pendingInvites.map((inv) {
                final shareId = inv['id']?.toString() ?? '';
                final devName = inv['device_name']?.toString() ?? 'Thiết bị';
                final ownerName = inv['owner_name']?.toString() ?? inv['owner_email']?.toString() ?? '';
                final roleStr = switch (inv['role']) {
                  'admin' => 'Quản trị',
                  'control' => 'Điều khiển',
                  _ => 'Chỉ xem',
                };
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: LiquidGlassBox(
                    borderRadius: 20,
                    blur: 18,
                    tint: const Color(0xFF34D399),
                    opacity: 0.18,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.mark_email_unread_rounded, color: Color(0xFF6EE7B7), size: 19),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                "Lời mời chia sẻ thiết bị qua Gmail",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          "$ownerName muốn chia sẻ \"$devName\" (Quyền: $roleStr)",
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: LiquidGlassButton(
                                borderRadius: 12,
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                opacity: 0.12,
                                onTap: () => _respondInvite(shareId, false),
                                child: const Text(
                                  "Từ chối",
                                  style: TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: LiquidGlassButton(
                                borderRadius: 12,
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                tint: const Color(0xFF34D399),
                                opacity: 0.34,
                                onTap: () => _respondInvite(shareId, true),
                                child: const Text(
                                  "Chấp nhận",
                                  style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
            const SizedBox(height: 18),
            Text(
              widget.lang == 'en' ? "Quick Scenes" : "Ngữ cảnh 1 chạm",
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                children: [
                  ('home', 'Về nhà', Icons.home_rounded, const Color(0xFF38BDF8)),
                  ('sleep', 'Đi ngủ', Icons.nightlight_round, const Color(0xFF818CF8)),
                  ('relax', 'Thư giãn', Icons.weekend_rounded, const Color(0xFF34D399)),
                  ('away', 'Ra ngoài', Icons.directions_walk_rounded, const Color(0xFFFB7185)),
                ].map((scene) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: LiquidGlassButton(
                      borderRadius: 16,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      tint: scene.$4,
                      opacity: 0.20,
                      onTap: () => _runScene(scene.$1),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(scene.$3, color: scene.$4, size: 17),
                          const SizedBox(width: 7),
                          Text(
                            scene.$2,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 22),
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
            final type = (d['type'] as String? ?? '').toLowerCase();
            final isAc = type == 'ac';
            final isOn = d['status'] as bool? ?? false;
            final color = _getColor(type);
            final accessRole = d['access_role']?.toString() ?? 'owner';
            final isShared = d['is_shared'] == true;
            final isReadOnly = accessRole == 'view';

            String statusText;
            String? badgeText;
            Color? badgeColor;

            if (isAc) {
              final rawTemp = d['temperature'] ?? d['value'] ?? 25;
              final tempInt = (rawTemp is num ? rawTemp.round() : int.tryParse(rawTemp.toString()) ?? 25).clamp(16, 30);
              final modeLabel = _acModeLabel(d['ac_mode']?.toString());
              statusText = isOn ? "$tempInt°C • $modeLabel" : "Đã tắt • $tempInt°C";
              badgeText = isReadOnly ? "Chỉ xem" : "$tempInt°C";
              badgeColor = isReadOnly ? const Color(0xFF818CF8) : const Color(0xFF38BDF8);
            } else {
              final liveCh = livePowerByDevice[id];
              final hasRelayPin = d['gpio_pin'] is num && [12, 8, 7].contains((d['gpio_pin'] as num).toInt());
              final chV = (liveCh?['voltage'] as num?)?.toDouble() ?? (isOn && pzemOnline ? pzemVoltage : 0.0);
              final chW = (liveCh?['power'] as num?)?.toDouble() ?? 0.0;
              final chI = (liveCh?['current'] as num?)?.toDouble() ?? 0.0;
              final hwFault = liveCh?['hw_fault'] == true || d['hw_fault'] == true;
              final acPresent = liveCh?['ac_present'] == true || d['ac_present'] == true;

              if (hasRelayPin && pzemOnline) {
                if (isOn) {
                  statusText = "${chV.toStringAsFixed(0)}V • ${chW.toStringAsFixed(1)}W • ${chI.toStringAsFixed(2)}A";
                } else {
                  statusText = "Đã tắt • 0V · 0W";
                }
                if (hwFault) {
                  badgeText = "Lỗi AC";
                  badgeColor = const Color(0xFFFB7185);
                } else if (isOn && acPresent) {
                  badgeText = "AC OK";
                  badgeColor = const Color(0xFF34D399);
                } else if (isShared) {
                  badgeText = isReadOnly ? "Chỉ xem" : "Chia sẻ";
                  badgeColor = isReadOnly ? const Color(0xFF818CF8) : const Color(0xFF34D399);
                }
              } else {
                statusText = isOn
                    ? (widget.lang == 'en' ? "Active" : "Đang bật")
                    : (widget.lang == 'en' ? "Off" : "Đã tắt");
                if (isShared) {
                  badgeText = isReadOnly ? "Chỉ xem" : "Chia sẻ";
                  badgeColor = isReadOnly ? const Color(0xFF818CF8) : const Color(0xFF34D399);
                }
              }
            }

            return DeviceCard(
              name: name,
              room: room,
              icon: _getIcon(type),
              isOn: isOn,
              activeColor: color,
              statusText: statusText,
              badgeText: badgeText,
              badgeColor: badgeColor,
              onTap: isAc ? () => _openAcControlSheet(d) : () => _toggleDevice(id, !isOn),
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

  Widget _buildPzemLiveCard() {
    final loadRatio = (pzemPower / 800.0).clamp(0.0, 1.0);
    final accent = pzemPower >= 650
        ? const Color(0xFFFB7185)
        : (pzemPower >= 350 ? const Color(0xFFFBBF24) : const Color(0xFF34D399));

    Widget metricChip(String label, String val, Color c) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
            ),
            child: Column(
              children: [
                Text(
                  label,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 10),
                  maxLines: 1,
                ),
                const SizedBox(height: 3),
                Text(
                  val,
                  style: TextStyle(color: c, fontSize: 12.5, fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        );

    return LiquidGlassBox(
      borderRadius: 22,
      blur: 20,
      tint: pzemOnline ? accent : Colors.white,
      opacity: pzemOnline ? 0.14 : 0.09,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, color: pzemOnline ? const Color(0xFFFBBF24) : Colors.white38, size: 19),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  "Điện năng trực tiếp • PZEM-004T",
                  style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (pzemOnline ? const Color(0xFF34D399) : Colors.white38).withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  pzemOnline ? "LIVE • ${pzemPower.toStringAsFixed(1)} W" : "Chờ 220V",
                  style: TextStyle(
                    color: pzemOnline ? const Color(0xFF6EE7B7) : Colors.white60,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              metricChip("Điện áp", "${pzemVoltage.toStringAsFixed(1)} V", const Color(0xFF38BDF8)),
              const SizedBox(width: 6),
              metricChip("Dòng điện", "${pzemCurrent.toStringAsFixed(2)} A", const Color(0xFFFBBF24)),
              const SizedBox(width: 6),
              metricChip("Điện năng", "${pzemEnergy.toStringAsFixed(3)} kWh", const Color(0xFF34D399)),
              const SizedBox(width: 6),
              metricChip("Hz · PF", "${pzemFreq.toStringAsFixed(0)} · ${pzemPf.toStringAsFixed(2)}", const Color(0xFFA78BFA)),
            ],
          ),
          if (pzemOnline) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: loadRatio > 0 ? loadRatio.clamp(0.02, 1.0) : 0.02,
                minHeight: 4,
                backgroundColor: Colors.white.withValues(alpha: 0.10),
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AnalyticsTab extends StatefulWidget {
  final String lang;
  final Function(String) tr;
  final AppThemeColors theme;
  const _AnalyticsTab({required this.lang, required this.tr, required this.theme});

  @override
  State<_AnalyticsTab> createState() => _AnalyticsTabState();
}

class _AnalyticsTabState extends State<_AnalyticsTab> {
  bool _loading = true;
  double _totalKwh = 0.0;
  int _totalEvents = 0;
  int _activeDevices = 0;
  int _totalDevices = 0;
  List<Map<String, dynamic>> _weekly = [];
  List<Map<String, dynamic>> _devices = [];
  double _pzemV = 0.0;
  double _pzemI = 0.0;
  double _pzemP = 0.0;
  double _pzemE = 0.0;
  double _pzemHz = 50.0;
  double _pzemPf = 0.0;
  Map<String, Map<String, dynamic>> _livePerDevice = {};
  StreamSubscription? _wsSub;

  void _applyLivePzem(Map<dynamic, dynamic> raw) {
    _pzemV = (raw['voltage'] as num?)?.toDouble() ?? _pzemV;
    _pzemI = (raw['current'] as num?)?.toDouble() ?? _pzemI;
    _pzemP = (raw['power'] as num?)?.toDouble() ?? _pzemP;
    _pzemE = (raw['energy'] as num?)?.toDouble() ?? _pzemE;
    _pzemHz = (raw['frequency'] as num?)?.toDouble() ?? _pzemHz;
    _pzemPf = (raw['pf'] as num?)?.toDouble() ?? _pzemPf;
    final perDev = raw['per_device'];
    if (perDev is Map) {
      final map = <String, Map<String, dynamic>>{};
      perDev.forEach((k, v) {
        if (v is Map) map[k.toString()] = Map<String, dynamic>.from(v);
      });
      if (map.isNotEmpty) _livePerDevice = map;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadSummary();
    _wsSub = WebSocketService().stream.listen((payload) {
      if (!mounted) return;
      final event = payload['event'] ?? payload['type'] ?? '';
      final data = payload['data'] ?? payload;
      if (event == 'power' && data is Map) {
        setState(() => _applyLivePzem(data));
      } else if (event == 'device_update' && data is Map) {
        final did = data['device_id']?.toString();
        if (did != null) {
          final idx = _devices.indexWhere((d) => d['device_id'] == did);
          if (idx != -1) {
            setState(() {
              _devices[idx]['status'] = data['status'] as bool? ?? _devices[idx]['status'];
              if (data.containsKey('ac_present')) _devices[idx]['ac_present'] = data['ac_present'];
              if (data.containsKey('hw_fault')) _devices[idx]['hw_fault'] = data['hw_fault'];
              _activeDevices = _devices.where((d) => d['status'] == true).length;
            });
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }

  Future<void> _loadSummary() async {
    final data = await ApiService.getAnalyticsSummary();
    if (!mounted) return;
    if (data != null) {
      setState(() {
        _totalKwh = (data['total_kwh'] as num?)?.toDouble() ?? 0.0;
        _totalEvents = (data['total_events'] as num?)?.toInt() ?? 0;
        _activeDevices = (data['active_devices'] as num?)?.toInt() ?? 0;
        _totalDevices = (data['total_devices'] as num?)?.toInt() ?? 0;
        _weekly = (data['weekly'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _devices = (data['devices'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final pzem = data['pzem'];
        if (pzem is Map) _applyLivePzem(pzem);
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
    }
  }

  IconData _iconForType(String type) => switch (type) {
        'ac' => Icons.ac_unit_rounded,
        'fan' => Icons.mode_fan_off_rounded,
        'light' || 'led' => Icons.lightbulb_rounded,
        'door' => Icons.lock_rounded,
        _ => Icons.devices_rounded,
      };

  Color _colorForType(String type) => switch (type) {
        'ac' => const Color(0xFF38BDF8),
        'fan' => const Color(0xFF34D399),
        'light' || 'led' => const Color(0xFFFBBF24),
        'door' => const Color(0xFF818CF8),
        _ => const Color(0xFF7DD3FC),
      };

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: const Color(0xFF38BDF8),
      backgroundColor: const Color(0xFF111B2E),
      onRefresh: _loadSummary,
      child: ListView(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 115),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                widget.tr('analytics_title'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.4,
                ),
              ),
              LiquidGlassButton(
                borderRadius: 14,
                padding: const EdgeInsets.all(9),
                opacity: 0.14,
                onTap: _loadSummary,
                child: const Icon(Icons.refresh_rounded, color: Colors.white70, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 1. Thẻ đo điện năng REALTIME PZEM-004T-100A-V3 (6 thông số)
          LiquidGlassBox(
            borderRadius: 26,
            tint: _pzemP >= 650 ? const Color(0xFFFB7185) : const Color(0xFF34D399),
            opacity: 0.18,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.electric_meter_rounded, color: Color(0xFFFBBF24), size: 22),
                        const SizedBox(width: 8),
                        const Text(
                          "PZEM-004T Realtime",
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: (_pzemV > 10 ? const Color(0xFF34D399) : Colors.white38).withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _pzemV > 10 ? "LIVE • 2s" : "Chưa có 220V",
                        style: TextStyle(
                          color: _pzemV > 10 ? const Color(0xFF6EE7B7) : Colors.white60,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _pzemMetricTile("Công suất", "${_pzemP.toStringAsFixed(1)} W", const Color(0xFFFBBF24)),
                    const SizedBox(width: 8),
                    _pzemMetricTile("Điện áp", "${_pzemV.toStringAsFixed(1)} V", const Color(0xFF38BDF8)),
                    const SizedBox(width: 8),
                    _pzemMetricTile("Dòng điện", "${_pzemI.toStringAsFixed(2)} A", const Color(0xFFFB923C)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _pzemMetricTile("Điện năng", "${_pzemE.toStringAsFixed(3)} kWh", const Color(0xFF34D399)),
                    const SizedBox(width: 8),
                    _pzemMetricTile("Tần số", "${_pzemHz.toStringAsFixed(1)} Hz", const Color(0xFFA78BFA)),
                    const SizedBox(width: 8),
                    _pzemMetricTile("Hệ số PF", _pzemPf.toStringAsFixed(2), const Color(0xFF7DD3FC)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Ngưỡng bảo vệ quá tải mạch LINHV3",
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 11.5),
                    ),
                    Text(
                      "${_pzemP.toStringAsFixed(1)} / 800 W",
                      style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (_pzemP / 800.0).clamp(0.015, 1.0),
                    minHeight: 6,
                    backgroundColor: Colors.white.withValues(alpha: 0.12),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _pzemP >= 650 ? const Color(0xFFFB7185) : const Color(0xFF34D399),
                    ),
                  ),
                ),
              ],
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
                      "${widget.tr('total_power')} (7 ngày)",
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13.5),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "${_totalKwh.toStringAsFixed(2)} kWh",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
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
                      child: Text(
                        "$_activeDevices/$_totalDevices đang bật • $_totalEvents lượt thao tác",
                        style: const TextStyle(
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
                  child: const Icon(Icons.bolt_rounded, color: Color(0xFFFBBF24), size: 34),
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
                  widget.tr('weekly_usage'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 18),
                if (_loading)
                  const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator(color: Color(0xFF38BDF8))),
                  )
                else
                  SizedBox(
                    height: 135,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: _weekly.map((day) {
                        final ratio = ((day['ratio'] as num?)?.toDouble() ?? 0.08).clamp(0.06, 1.0);
                        final kwh = (day['kwh'] as num?)?.toDouble() ?? 0.0;
                        final label = day['label']?.toString() ?? '';
                        final isPeak = ratio >= 0.85 && kwh > 0;
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              kwh.toStringAsFixed(1),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.55),
                                fontSize: 10.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              width: 24,
                              height: 86 * ratio,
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
                              label,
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
            widget.tr('device_usage'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (_devices.isEmpty && !_loading)
            const LiquidGlassBox(
              borderRadius: 20,
              opacity: 0.10,
              padding: EdgeInsets.all(20),
              child: Center(
                child: Text("Chưa có dữ liệu thống kê thiết bị.", style: TextStyle(color: Colors.white60)),
              ),
            )
          else
            ..._devices.map((item) {
              final did = item['device_id']?.toString() ?? '';
              final type = item['type']?.toString().toLowerCase() ?? 'unknown';
              final color = _colorForType(type);
              final icon = _iconForType(type);
              final kwh = (item['kwh'] as num?)?.toDouble() ?? 0.0;
              final events = (item['events'] as num?)?.toInt() ?? 0;
              final ratio = ((item['ratio'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0);
              final isOn = item['status'] == true;
              final gpioPin = (item['gpio_pin'] as num?)?.toInt();
              final relayTag = switch (gpioPin) {
                12 => 'Relay 1 • GPIO 12',
                8 => 'Relay 2 • GPIO 8',
                7 => 'Relay 3 • GPIO 7',
                16 => 'Mở rộng • GPIO 16',
                _ => item['room']?.toString() ?? '',
              };
              final liveCh = _livePerDevice[did];
              final liveV = (liveCh?['voltage'] as num?)?.toDouble() ??
                  (item['live_voltage'] as num?)?.toDouble() ??
                  (isOn && _pzemV > 10 ? _pzemV : 0.0);
              final liveW = (liveCh?['power'] as num?)?.toDouble() ??
                  (item['live_power'] as num?)?.toDouble() ??
                  0.0;
              final liveI = (liveCh?['current'] as num?)?.toDouble() ??
                  (item['live_current'] as num?)?.toDouble() ??
                  0.0;
              final acOk = liveCh?['ac_present'] == true || item['ac_present'] == true;
              final hwFault = liveCh?['hw_fault'] == true || item['hw_fault'] == true;

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: LiquidGlassBox(
                  borderRadius: 20,
                  tint: hwFault ? const Color(0xFFFB7185) : (isOn ? color : Colors.white),
                  opacity: isOn ? 0.16 : 0.10,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.20),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(icon, color: color, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        item['name']?.toString() ?? '',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14.5,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                      decoration: BoxDecoration(
                                        color: (hwFault
                                                ? const Color(0xFFFB7185)
                                                : (isOn ? const Color(0xFF34D399) : Colors.white38))
                                            .withValues(alpha: 0.22),
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      child: Text(
                                        hwFault
                                            ? "Lỗi AC"
                                            : (isOn ? (acOk ? "BẬT • AC OK" : "ĐANG BẬT") : "ĐÃ TẮT"),
                                        style: TextStyle(
                                          color: hwFault
                                              ? const Color(0xFFFDA4AF)
                                              : (isOn ? const Color(0xFF6EE7B7) : Colors.white60),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  "$relayTag • ${kwh.toStringAsFixed(3)} kWh • $events lượt",
                                  style: TextStyle(color: Colors.white.withValues(alpha: 0.58), fontSize: 11.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _pzemMetricTile("Điện áp", "${liveV.toStringAsFixed(1)} V", const Color(0xFF38BDF8)),
                          const SizedBox(width: 6),
                          _pzemMetricTile("Công suất", "${liveW.toStringAsFixed(1)} W", const Color(0xFFFBBF24)),
                          const SizedBox(width: 6),
                          _pzemMetricTile("Dòng điện", "${liveI.toStringAsFixed(2)} A", const Color(0xFF34D399)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 5,
                          backgroundColor: Colors.white.withValues(alpha: 0.10),
                          valueColor: AlwaysStoppedAnimation<Color>(color),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _pzemMetricTile(String label, String value, Color tint) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.56), fontSize: 10),
              maxLines: 1,
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(color: tint, fontWeight: FontWeight.bold, fontSize: 12.5),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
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
  final String assistantName;
  final bool wakeWordEnabled;
  final Future<void> Function(String) onAssistantNameChanged;
  final Future<void> Function(bool) onWakeWordChanged;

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
    required this.assistantName,
    required this.wakeWordEnabled,
    required this.onAssistantNameChanged,
    required this.onWakeWordChanged,
  });

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  bool _notifEnabled = true;
  bool _faceIdEnabled = true;
  int _savedAccountCount = 0;
  String _selectedVoiceId = 'edge_female';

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

  void _showAssistantNameSheet() {
    final nameCtrl = TextEditingController(text: widget.assistantName);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
        ),
        child: LiquidGlassBox(
          borderRadius: 28,
          blur: 20,
          opacity: 0.18,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, color: Color(0xFF38BDF8), size: 22),
                  SizedBox(width: 10),
                  Text(
                    "Đặt tên Trợ lý AI",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Sau khi đặt tên, chỉ cần nói "Hey <tên>" để đánh thức trợ lý.',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.68), fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: VoiceService.presetNames.map((preset) {
                  final selected = preset.toLowerCase() == widget.assistantName.toLowerCase();
                  return GestureDetector(
                    onTap: () => nameCtrl.text = preset,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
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
                        preset,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              LiquidGlassTextField(
                controller: nameCtrl,
                hintText: "Nhập tên bạn thích (vd: Nova, Mimi...)",
                prefixIcon: Icons.badge_outlined,
              ),
              const SizedBox(height: 16),
              LiquidGlassButton(
                tint: const Color(0xFF38BDF8),
                opacity: 0.34,
                borderRadius: 16,
                onTap: () async {
                  final next = nameCtrl.text.trim();
                  if (next.isEmpty) return;
                  Navigator.pop(sheetCtx);
                  await widget.onAssistantNameChanged(next);
                },
                child: const Text(
                  "Lưu tên trợ lý",
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
          onTap: () => Navigator.push(
            context,
            CupertinoPageRoute(builder: (_) => const HomeMembersScreen()),
          ),
          child: const LiquidGlassBox(
            borderRadius: 20,
            tint: Color(0xFF38BDF8),
            opacity: 0.16,
            padding: EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.groups_rounded, color: Color(0xFF38BDF8)),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Thành viên gia đình (Cả nhà)",
                        style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        "Thêm thành viên điều khiển toàn bộ thiết bị trong nhà",
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                    ],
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
          onTap: _showAssistantNameSheet,
          child: LiquidGlassBox(
            borderRadius: 20,
            opacity: 0.12,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome_rounded, color: Color(0xFF38BDF8)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Tên Trợ lý AI",
                        style: TextStyle(color: Colors.white, fontSize: 15),
                      ),
                      Text(
                        '${widget.assistantName}  •  Gọi: "Hey ${widget.assistantName}"',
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
              const Icon(Icons.hearing_rounded, color: Color(0xFF34D399)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Gọi rảnh tay ("Hey ${widget.assistantName}")',
                      style: const TextStyle(color: Colors.white, fontSize: 15),
                    ),
                    const Text(
                      "Tự bật trợ lý khi nghe gọi tên, không cần tì nút",
                      style: TextStyle(color: Colors.white54, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              CupertinoSwitch(
                value: widget.wakeWordEnabled,
                activeTrackColor: const Color(0xFF34D399),
                onChanged: (v) => widget.onWakeWordChanged(v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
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
