import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

class VoiceOption {
  final String id;
  final String label;
  final String subtitle;

  const VoiceOption({
    required this.id,
    required this.label,
    required this.subtitle,
  });
}

/// Quản lý phát giọng nói tự nhiên cho Trợ lý AI:
/// - Ưu tiên phát âm thanh Neural/Natural MP3/WAV từ Backend `/ai/tts` (rõ, tự nhiên như người thật)
/// - Tự động dự phòng bằng `flutter_tts` nếu mất mạng
class VoiceService {
  static const String _keyVoiceId = 'ai_voice_id_v1';

  static const List<VoiceOption> options = [
    VoiceOption(
      id: 'google_vi',
      label: 'Tiếng Việt Tự Nhiên',
      subtitle: 'Giọng nữ mượt mà, rõ ràng, ổn định',
    ),
    VoiceOption(
      id: 'piper_vi',
      label: 'Piper Neural (Offline)',
      subtitle: 'Model Neural chạy 100% nội bộ trên server',
    ),
    VoiceOption(
      id: 'edge_female',
      label: 'Hoài My Neural (Nữ)',
      subtitle: 'Giọng Neural AI nữ miền Bắc',
    ),
    VoiceOption(
      id: 'edge_male',
      label: 'Nam Minh Neural (Nam)',
      subtitle: 'Giọng Neural AI nam trầm ấm',
    ),
  ];

  static final AudioPlayer _player = AudioPlayer();
  static final FlutterTts _fallbackTts = FlutterTts();
  static bool _ttsReady = false;

  static Future<String> getSelectedVoice() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyVoiceId) ?? 'google_vi';
  }

  static Future<void> setSelectedVoice(String voiceId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyVoiceId, voiceId);
  }

  static VoiceOption getOptionById(String id) {
    return options.firstWhere(
      (o) => o.id == id,
      orElse: () => options.first,
    );
  }

  static Future<void> _ensureFallbackTts() async {
    if (_ttsReady) return;
    try {
      await _fallbackTts.setLanguage('vi-VN');
      await _fallbackTts.setSpeechRate(0.52);
      await _fallbackTts.setPitch(1.02);
      _ttsReady = true;
    } catch (_) {}
  }

  static Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _fallbackTts.stop();
    } catch (_) {}
  }

  static Future<void> speak(String text, {String? overrideVoice}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    await stop();
    final voice = overrideVoice ?? await getSelectedVoice();

    final audio = await ApiService.synthesizeSpeech(trimmed, voice: voice);
    if (audio != null && audio.bytes.isNotEmpty) {
      try {
        await _player.play(BytesSource(audio.bytes, mimeType: audio.mimeType));
        return;
      } catch (_) {}
    }

    // Fallback sang TTS thiết bị nếu server chưa sẵn sàng
    await _ensureFallbackTts();
    try {
      await _fallbackTts.speak(trimmed);
    } catch (_) {}
  }
}
