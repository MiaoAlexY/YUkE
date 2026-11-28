// 真机和网页上的录音。网页用浏览器麦克风，没授权或没有设备时抛错，由跟读界面降级。

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'voice.dart';

class DeviceVoice implements Voice {
  final AudioRecorder _rec = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();

  RecordConfig get _config => RecordConfig(
        encoder: kIsWeb ? AudioEncoder.opus : AudioEncoder.aacLc,
        numChannels: 1,
      );

  @override
  Future<bool> canRecord() async {
    try {
      return await _rec.hasPermission();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> start() async {
    // 网页要在点击的同一轮里调用 start，权限弹窗才能出现。先不 await 别的异步操作。
    if (kIsWeb) {
      _player.stop();
      await _rec.start(_config, path: '');
      return;
    }
    final dir = await getTemporaryDirectory();
    await _player.stop();
    await _rec.start(_config, path: '${dir.path}/keyu-follow.m4a');
  }

  @override
  Future<String?> stop() async {
    try {
      return await _rec.stop();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> play(String source) async {
    await _player.stop();
    final src = source.startsWith('blob:') || source.startsWith('http') || source.startsWith('data:')
        ? UrlSource(source)
        : DeviceFileSource(source);
    await _player.play(src);
  }

  @override
  Future<void> stopPlayback() => _player.stop();
}
