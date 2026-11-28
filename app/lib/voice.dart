// 跟读录音与回放。录音留在本机，不上传。
// 麦克风不可用时由界面降级为「只听标准发音」。
// samples 是录音过程中的音量，供本地估算分使用；没有样本时不打分。

import 'follow_score.dart';

abstract class Voice {
  /// 当前是否可以开始录音。检查失败时返回 false，不要抛到界面。
  Future<bool> canRecord();

  Future<void> start();

  /// 停止录音，返回可回放的地址。失败返回 null。
  Future<String?> stop();

  Future<void> play(String source);

  Future<void> stopPlayback();

  /// 本次录音采到的音量。start 时清空。
  List<LevelSample> get samples;
}

/// 测试用：不碰真实麦克风。
class MemoryVoice implements Voice {
  MemoryVoice({this.allow = true, this.script = const []});
  bool allow;

  /// start 时复制到 samples，测试用它假装采到了音量。
  List<LevelSample> script;
  bool recording = false;
  int takes = 0;
  String? lastPlayed;

  @override
  List<LevelSample> samples = [];

  @override
  Future<bool> canRecord() async => allow;

  @override
  Future<void> start() async {
    if (!allow) throw StateError('麦克风不可用');
    recording = true;
    samples = [...script];
  }

  @override
  Future<String?> stop() async {
    if (!recording) return null;
    recording = false;
    takes++;
    return 'mem-$takes';
  }

  @override
  Future<void> play(String source) async {
    lastPlayed = source;
  }

  @override
  Future<void> stopPlayback() async {}
}
