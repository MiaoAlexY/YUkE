// 真机和网页上的录音。网页用浏览器麦克风，没授权或没有设备时抛错，由跟读界面降级。

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'follow_score.dart';
import 'voice.dart';

class DeviceVoice implements Voice {
  final AudioRecorder _rec = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Amplitude>? _amps;
  int _t0 = 0;
  int _take = 0;

  @override
  List<LevelSample> samples = [];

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

  void _listenLevel() {
    _amps?.cancel();
    _t0 = DateTime.now().millisecondsSinceEpoch;
    samples = [];
    _amps = _rec.onAmplitudeChanged(const Duration(milliseconds: 100)).listen(
      (amp) => samples.add(LevelSample(DateTime.now().millisecondsSinceEpoch - _t0, amp.current)),
      onError: (_, _) {},
    );
  }

  @override
  Future<void> start() async {
    _listenLevel();
    // 网页要在点击的同一轮里调用 start，权限弹窗才能出现。先不 await 别的异步操作。
    if (kIsWeb) {
      _player.stop();
      await _rec.start(_config, path: '');
      return;
    }
    final dir = await getTemporaryDirectory();
    _take++;
    await _player.stop();
    await _rec.start(_config, path: '${dir.path}/keyu-follow-$_take.m4a');
  }

  @override
  Future<String?> stop() async {
    await _amps?.cancel();
    _amps = null;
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
