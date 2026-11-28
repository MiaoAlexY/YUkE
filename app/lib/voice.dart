// 跟读录音与回放。评分尚未定，这里只录、只放。
// 麦克风不可用时由界面降级为「只听标准发音」。录音留在本机，不上传。

abstract class Voice {
  /// 当前是否可以开始录音。检查失败时返回 false，不要抛到界面。
  Future<bool> canRecord();

  Future<void> start();

  /// 停止录音，返回可回放的地址。失败返回 null。
  Future<String?> stop();

  Future<void> play(String source);

  Future<void> stopPlayback();
}

/// 测试用：不碰真实麦克风。
class MemoryVoice implements Voice {
  MemoryVoice({this.allow = true});
  bool allow;
  bool recording = false;
  int takes = 0;
  String? lastPlayed;

  @override
  Future<bool> canRecord() async => allow;

  @override
  Future<void> start() async {
    if (!allow) throw StateError('麦克风不可用');
    recording = true;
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
