// 跟读评分的本地实现。录音不上传。
//
// 这不是发音准确度评测。文档里的厂商（科大讯飞、腾讯云等）和「是否给单词 / 课文跟读打准确度分」都还没定。
// 当前只根据本机采集的音量，估算「有没有说出足够长的一段声音」（完整度）和「会不会过短、过长或中间停太久」（流畅度）。
// 准确度留空。换评测时实现 FollowScorer，并在 AppScope 里换上即可。
//
// 低于 60、高于 85 来自金句闯关的建议提示，这里只决定文案，不拦截「继续」。60–85 算不算通过仍待确认。

class LevelSample {
  const LevelSample(this.atMs, this.db);
  final int atMs;

  /// dBFS，越大越响，0 为最大。安静时插件常给到约 -160。
  final double db;
}

class FollowScore {
  const FollowScore({required this.overall, required this.completeness, required this.fluency, required this.hint});
  final int overall;
  final int completeness;
  final int fluency;

  /// 本地音量估算不给准确度。接入评测后再填。
  final int? accuracy = null;
  final String hint;

  static const source = 'local-energy';
}

abstract class FollowScorer {
  String get id;
  FollowScore? score(String target, List<LevelSample> samples);
}

class LocalEnergyScorer implements FollowScorer {
  const LocalEnergyScorer();

  @override
  String get id => FollowScore.source;

  @override
  FollowScore? score(String target, List<LevelSample> samples) => scoreFollow(target, samples);
}

/// 比这更响，记为「在出声」。
const voicedDb = -45.0;

const followHintLow = 60;
const followHintHigh = 85;

/// 按词数估计正常跟读要多久。一个词至少约 0.7 秒。
int expectedSpeakMs(String target) {
  final words = target.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
  if (words <= 0) return 700;
  final ms = words * 450;
  return ms < 700 ? 700 : ms;
}

String followHintText(int overall) {
  if (overall >= followHintHigh) return '读得不错';
  if (overall < followHintLow) return '可以再试一次';
  return '可以再试，也可以先继续';
}

/// 样本少于两帧、或有效时长太短时返回 null，界面改为只回放、不打分。
FollowScore? scoreFollow(String target, List<LevelSample> samples) {
  if (samples.length < 2) return null;
  final sorted = [...samples]..sort((a, b) => a.atMs.compareTo(b.atMs));
  var voiced = 0;
  var total = 0;
  var silentRun = 0;
  var heard = false;
  var gapMs = 0;
  var toggles = 0;
  for (var i = 1; i < sorted.length; i++) {
    final dt = sorted[i].atMs - sorted[i - 1].atMs;
    if (dt <= 0) continue;
    // 采样大约 100ms 一帧。停顿按连续安静时间累计，超过 2 秒的间隔也算，不再丢掉。
    final slice = dt > 30000 ? 30000 : dt;
    total += slice;
    final loud = sorted[i].db > voicedDb;
    if (loud) {
      if (heard && silentRun >= 400) {
        gapMs += silentRun;
      } else if (heard && silentRun == 0 && slice >= 400) {
        gapMs += slice;
      }
      if (heard && silentRun > 0) toggles++;
      silentRun = 0;
      heard = true;
      voiced += slice;
    } else {
      if (heard && silentRun == 0) toggles++;
      silentRun += slice;
    }
  }
  if (total < 200) return null;

  final expected = expectedSpeakMs(target);
  final completeness = (voiced / expected * 100).round().clamp(0, 100);
  var fluency = 100;
  final ratio = voiced / expected;
  if (ratio < 0.45) fluency -= ((0.45 - ratio) * 120).round();
  if (ratio > 1.8) fluency -= ((ratio - 1.8) * 40).round();
  if (gapMs >= 400) fluency -= (gapMs / 400).ceil() * 15;
  // 出声和安静频繁交替（大约一帧一换）不是连贯跟读。
  if (toggles >= 4) fluency -= toggles * 8;
  if (total > 0 && voiced / total < 0.35) fluency -= 20;
  fluency = fluency.clamp(0, 100);
  // 停顿很长或拖得太久时，流畅度要能把总分拉到 60 以下，不能被完整度 100 钉死。
  final overall = (gapMs >= 400 || ratio > 1.8
          ? completeness * 0.4 + fluency * 0.6
          : completeness * 0.6 + fluency * 0.4)
      .round()
      .clamp(0, 100);
  return FollowScore(
    overall: overall,
    completeness: completeness,
    fluency: fluency,
    hint: followHintText(overall),
  );
}
