// 各端 TTS 语速刻度不同，网页还要能从下划线 locale 里选出英音 / 美音。

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keyu_app/models.dart';
import 'package:keyu_app/speech.dart';

void main() {
  test('原生 iOS 和 macOS 用 0.45，安卓和其他原生用 0.9', () {
    expect(speechRateFor(false, TargetPlatform.iOS), 0.45);
    expect(speechRateFor(false, TargetPlatform.macOS), 0.45);
    expect(speechRateFor(false, TargetPlatform.android), 0.9);
    expect(speechRateFor(false, TargetPlatform.windows), 0.9);
    expect(speechRateFor(false, TargetPlatform.linux), 0.9);
    expect(speechRateFor(false, TargetPlatform.fuchsia), 0.9);
  });

  test('手机网页用 0.9，桌面网页保持 0.45', () {
    expect(speechRateFor(true, TargetPlatform.iOS), 0.9);
    expect(speechRateFor(true, TargetPlatform.android), 0.9);
    expect(speechRateFor(true, TargetPlatform.macOS), 0.45);
    expect(speechRateFor(true, TargetPlatform.windows), 0.45);
    expect(speechRateFor(true, TargetPlatform.linux), 0.45);
  });

  test('嗓音 locale 的下划线和连字符都能对上英音美音', () {
    final voices = [
      {'name': 'Tingting', 'locale': 'zh_CN'},
      {'name': 'Samantha', 'locale': 'en_US'},
      {'name': 'Daniel', 'locale': 'en-GB'},
    ];
    expect(pickEnglishVoice(voices, Accent.us)?['name'], 'Samantha');
    expect(pickEnglishVoice(voices, Accent.uk)?['name'], 'Daniel');
    expect(pickEnglishVoice(const [], Accent.us), isNull);
    expect(pickEnglishVoice([{'name': 'Tingting', 'locale': 'zh-CN'}], Accent.us), isNull);
  });

  test('嗓音一直不出现时不等过大约 1 秒', () async {
    final started = DateTime.now();
    final picked = await waitForEnglishVoice(
      () async => const [],
      Accent.us,
      timeout: const Duration(milliseconds: 200),
      interval: const Duration(milliseconds: 50),
    );
    expect(picked, isNull);
    expect(DateTime.now().difference(started).inMilliseconds, lessThan(1000));
  });
}
