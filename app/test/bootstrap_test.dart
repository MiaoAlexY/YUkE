// 网页启动顺序：绑定必须先于录音和朗读插件，否则白屏。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('main 先初始化绑定，再构造录音和朗读', () {
    final src = File('lib/main.dart').readAsStringSync();
    final initAt = src.indexOf('WidgetsFlutterBinding.ensureInitialized()');
    final speechAt = src.indexOf('Speech()');
    final voiceAt = src.indexOf('DeviceVoice()');
    expect(initAt, greaterThanOrEqualTo(0), reason: 'main 要调用 WidgetsFlutterBinding.ensureInitialized');
    expect(speechAt, greaterThan(initAt));
    expect(voiceAt, greaterThan(initAt));
  });
}
