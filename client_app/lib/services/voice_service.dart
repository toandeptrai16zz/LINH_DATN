import 'dart:async';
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

/// Quản lý tên Trợ lý AI, nhận diện câu gọi rảnh tay ("Hey <Tên>") và phát giọng đọc tự nhiên
class VoiceService {
  static const String _keyVoiceId = 'ai_voice_id_v1';
  static const String _keyAssistantName = 'ai_assistant_name_v1';
  static const String _keyWakeWordEnabled = 'ai_wake_word_enabled_v1';

  static const List<String> presetNames = ['Nova', 'Mimi', 'Luna', 'Jarvis', 'Nhà'];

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
  static bool isSpeaking = false;

  static Future<String> getSelectedVoice() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyVoiceId) ?? 'google_vi';
  }

  static Future<void> setSelectedVoice(String voiceId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyVoiceId, voiceId);
  }

  static Future<String> getAssistantName() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyAssistantName)?.trim() ?? '';
    return saved.isNotEmpty ? saved : 'Nova';
  }

  static Future<void> setAssistantName(String name) async {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAssistantName, cleaned);
  }

  static Future<bool> getWakeWordEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyWakeWordEnabled) ?? true;
  }

  static Future<void> setWakeWordEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyWakeWordEnabled, enabled);
  }

  static VoiceOption getOptionById(String id) {
    return options.firstWhere(
      (o) => o.id == id,
      orElse: () => options.first,
    );
  }

  /// Chuẩn hóa tiếng Việt không dấu để bắt câu gọi "Hey <Tên>" thật nhạy
  static String normalizeVietnamese(String input) {
    var s = input.toLowerCase();
    const map = {
      'à': 'a', 'á': 'a', 'ạ': 'a', 'ả': 'a', 'ã': 'a',
      'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ậ': 'a', 'ẩ': 'a', 'ẫ': 'a',
      'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ặ': 'a', 'ẳ': 'a', 'ẵ': 'a',
      'è': 'e', 'é': 'e', 'ẹ': 'e', 'ẻ': 'e', 'ẽ': 'e',
      'ê': 'e', 'ề': 'e', 'ế': 'e', 'ệ': 'e', 'ể': 'e', 'ễ': 'e',
      'ì': 'i', 'í': 'i', 'ị': 'i', 'ỉ': 'i', 'ĩ': 'i',
      'ò': 'o', 'ó': 'o', 'ọ': 'o', 'ỏ': 'o', 'õ': 'o',
      'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ộ': 'o', 'ổ': 'o', 'ỗ': 'o',
      'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ợ': 'o', 'ở': 'o', 'ỡ': 'o',
      'ù': 'u', 'ú': 'u', 'ụ': 'u', 'ủ': 'u', 'ũ': 'u',
      'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ự': 'u', 'ử': 'u', 'ữ': 'u',
      'ỳ': 'y', 'ý': 'y', 'ỵ': 'y', 'ỷ': 'y', 'ỹ': 'y',
      'đ': 'd',
    };
    map.forEach((k, v) => s = s.replaceAll(k, v));
    s = s.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Kiểm tra xem câu nói có chứa từ đánh thức ("Hey <Tên>", "Ê <Tên>", "<Tên> ơi"...) không
  static ({bool triggered, String remainingCommand}) matchWakeWord(
    String rawTranscript,
    String assistantName,
  ) {
    final normText = normalizeVietnamese(rawTranscript);
    final normName = normalizeVietnamese(assistantName);
    if (normText.isEmpty || normName.isEmpty) {
      return (triggered: false, remainingCommand: '');
    }

    // Các cách phát âm tiếng Việt mà Speech-To-Text hay nhận nhầm cho tên phổ biến
    final variants = <String>{normName};
    if (normName == 'nova') variants.addAll(['no va', 'no ba', 'nava']);
    if (normName == 'luna') variants.addAll(['lu na', 'lu nha']);
    if (normName == 'mimi') variants.addAll(['mi mi', 'my my']);
    if (normName == 'jarvis') variants.addAll(['gia vit', 'ja vis', 'da vit', 'tra vit']);

    final prefixes = ['hey', 'hay', 'hi', 'he', 'ok', 'oke', 'oi', 'e', 'chao'];

    for (final v in variants) {
      // 1. Dạng "<prefix> <tên> [lệnh]"
      for (final p in prefixes) {
        final pattern = RegExp('\\b${RegExp.escape(p)}\\s+${RegExp.escape(v)}\\b');
        final m = pattern.firstMatch(normText);
        if (m != null) {
          final rest = _extractOriginalAfter(rawTranscript, m.end, normText);
          return (triggered: true, remainingCommand: rest);
        }
      }
      // 2. Dạng "<tên> ơi [lệnh]"
      final suffixPattern = RegExp('\\b${RegExp.escape(v)}\\s+oi\\b');
      final sm = suffixPattern.firstMatch(normText);
      if (sm != null) {
        final rest = _extractOriginalAfter(rawTranscript, sm.end, normText);
        return (triggered: true, remainingCommand: rest);
      }
    }

    return (triggered: false, remainingCommand: '');
  }

  static String _extractOriginalAfter(String raw, int normEndIdx, String normText) {
    final tailNorm = normText.substring(normEndIdx).trim();
    if (tailNorm.isEmpty) return '';
    // Giữ bản có dấu tương ứng theo số từ ở cuối câu gốc
    final tailWordCount = tailNorm.split(' ').length;
    final rawWords = raw.trim().split(RegExp(r'\s+'));
    if (rawWords.length >= tailWordCount) {
      return rawWords.sublist(rawWords.length - tailWordCount).join(' ').trim();
    }
    return tailNorm;
  }

  static Future<void> _ensureFallbackTts() async {
    if (_ttsReady) return;
    try {
      await _fallbackTts.setLanguage('vi-VN');
      await _fallbackTts.setSpeechRate(0.52);
      await _fallbackTts.setPitch(1.02);
      await _fallbackTts.awaitSpeakCompletion(true);
      _ttsReady = true;
    } catch (_) {}
  }

  static Future<void> stop() async {
    isSpeaking = false;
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
    isSpeaking = true;
    final voice = overrideVoice ?? await getSelectedVoice();

    try {
      final audio = await ApiService.synthesizeSpeech(trimmed, voice: voice);
      if (audio != null && audio.bytes.isNotEmpty) {
        try {
          final doneFuture = _player.onPlayerComplete.first.timeout(
            const Duration(seconds: 18),
            onTimeout: () {},
          );
          await _player.play(BytesSource(audio.bytes, mimeType: audio.mimeType));
          await doneFuture;
          return;
        } catch (_) {}
      }

      // Fallback sang TTS thiết bị nếu server chưa sẵn sàng
      await _ensureFallbackTts();
      try {
        await _fallbackTts.speak(trimmed);
      } catch (_) {}
    } finally {
      isSpeaking = false;
    }
  }
}
