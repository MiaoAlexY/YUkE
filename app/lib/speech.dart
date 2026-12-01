// 发音：MVP 用系统 TTS（网页版走浏览器 speechSynthesis），支持英音 / 美音切换。
// 教研提供真人音频或预生成 TTS 音频后，改为播放 CDN 音频文件。

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'models.dart';

/// 网页上 stop 之后要等浏览器把 cancel 的 onEnd 走完，再 speak 才不会被丢掉。
const webStopToSpeakDelay = Duration(milliseconds: 120);

/// 手机浏览器的嗓音列表经常晚到，最多等这么久。
const webVoiceWait = Duration(seconds: 1);

/// 各端语速不是同一个刻度。
/// 网页 Speech API 把 1.0 当正常，0.45 会慢一半以上，手机浏览器更明显。
/// iOS / macOS 原生 AVSpeech 里大约 0.5 才是正常，所以原生仍用 0.45。
/// 安卓原生和手机网页用 0.9，略慢于 1.0，方便跟读。
double speechRateFor(bool isWeb, TargetPlatform platform) {
  final mobile = platform == TargetPlatform.iOS || platform == TargetPlatform.android;
  if (isWeb) return mobile ? 0.9 : 0.45;
  if (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) return 0.45;
  return 0.9;
}

String _localeKey(String locale) => locale.replaceAll('_', '-').toLowerCase();

/// 从浏览器返回的嗓音里选出英音或美音。locale 里的下划线按连字符比较。
Map<String, String>? pickEnglishVoice(List<Map<String, String>> voices, Accent accent) {
  final want = accent == Accent.uk ? 'en-gb' : 'en-us';
  for (final voice in voices) {
    final locale = voice['locale'] ?? '';
    final key = _localeKey(locale);
    if (key == want || key.startsWith('$want-')) return voice;
  }
  return null;
}

List<Map<String, String>> voiceMaps(dynamic raw) {
  if (raw is! List) return const [];
  final out = <Map<String, String>>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final locale = (item['locale'] ?? item['lang'])?.toString() ?? '';
    if (locale.isEmpty) continue;
    out.add({'name': item['name']?.toString() ?? '', 'locale': locale});
  }
  return out;
}

/// 嗓音列表空着时隔一小会儿再问，直到选中或超时。
Future<Map<String, String>?> waitForEnglishVoice(
  Future<List<Map<String, String>>> Function() load,
  Accent accent, {
  Duration timeout = webVoiceWait,
  Duration interval = const Duration(milliseconds: 100),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (true) {
    final picked = pickEnglishVoice(await load(), accent);
    if (picked != null) return picked;
    if (!DateTime.now().isBefore(deadline)) return null;
    await Future<void>.delayed(interval);
  }
}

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
      final lang = _accent == Accent.uk ? 'en-GB' : 'en-US';
      if (kIsWeb) {
        Map<String, String>? voice;
        try {
          voice = await waitForEnglishVoice(() async => voiceMaps(await _tts.getVoices), _accent);
        } catch (_) {}
        await _tts.setLanguage(lang);
        if (voice != null && (voice['name'] ?? '').isNotEmpty) {
          try {
            await _tts.setVoice(voice);
          } catch (_) {}
        }
      } else {
        await _tts.setLanguage(lang);
      }
      await _tts.setSpeechRate(speechRateFor(kIsWeb, defaultTargetPlatform));
    } catch (_) {}
    _ready = true;
  }

  Future<void> _gapAfterStop() async {
    if (kIsWeb) await Future<void>.delayed(webStopToSpeakDelay);
  }

  Future<void> speak(String text) async {
    try {
      await _prepare();
      await _tts.stop();
      await _gapAfterStop();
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
      await _gapAfterStop();
      await _tts.speak(text).timeout(const Duration(seconds: 20));
    } catch (_) {}
    try {
      await _tts.awaitSpeakCompletion(false);
    } catch (_) {}
  }
}
