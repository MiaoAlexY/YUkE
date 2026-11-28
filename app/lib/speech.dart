// 发音：MVP 用系统 TTS（网页版走浏览器 speechSynthesis），支持英音 / 美音切换。
// 教研提供真人音频或预生成 TTS 音频后，改为播放 CDN 音频文件。

import 'package:flutter_tts/flutter_tts.dart';

import 'models.dart';

class Speech {
  final FlutterTts _tts = FlutterTts();
  Accent _accent = Accent.us;
  bool _ready = false;

  Future<void> setAccent(Accent accent) async {
    _accent = accent;
    _ready = false;
  }

  Future<void> _prepare() async {
    if (_ready) return;
    try {
      await _tts.setLanguage(_accent == Accent.uk ? 'en-GB' : 'en-US');
      await _tts.setSpeechRate(0.45);
    } catch (_) {}
    _ready = true;
  }

  Future<void> speak(String text) async {
    try {
      await _prepare();
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {
      // 设备不支持 TTS 时静默降级，不影响学习流程
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  /// 说完再返回，给课文自动播放用。插件不回调时最多等 20 秒，并关掉「说完再返回」。
  Future<void> speakAndWait(String text) async {
    try {
      await _prepare();
      await _tts.awaitSpeakCompletion(true);
      await _tts.stop();
      await _tts.speak(text).timeout(const Duration(seconds: 20));
    } catch (_) {}
    try {
      await _tts.awaitSpeakCompletion(false);
    } catch (_) {}
  }
}
