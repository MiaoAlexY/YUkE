import 'package:flutter_test/flutter_test.dart';
import 'package:keyu_app/follow_score.dart';

List<LevelSample> _steady(int ms, double db) => [for (var t = 0; t <= ms; t += 100) LevelSample(t, db)];

void main() {
  test('音量够、时长接近目标时完整度和流畅度都高，准确度为空', () {
    final score = scoreFollow('habit', _steady(800, -15));
    expect(score, isNotNull);
    expect(score!.completeness, greaterThanOrEqualTo(85));
    expect(score.fluency, greaterThanOrEqualTo(85));
    expect(score.overall, greaterThanOrEqualTo(followHintHigh));
    expect(score.accuracy, isNull);
    expect(score.hint, '读得不错');
    expect(LocalEnergyScorer().id, 'local-energy');
  });

  test('一直很安静时分低，并提示可以再试', () {
    final score = scoreFollow('habit', _steady(800, -80));
    expect(score, isNotNull);
    expect(score!.completeness, 0);
    expect(score.overall, lessThan(followHintLow));
    expect(score.hint, '可以再试一次');
  });

  test('句子按词数拉长预期时长', () {
    expect(expectedSpeakMs('habit'), 700);
    expect(expectedSpeakMs('Hear it then say it now'), 6 * 450);
  });

  test('大约 100ms 一帧的中间停顿会降分', () {
    final samples = <LevelSample>[
      ..._steady(400, -15),
      for (var t = 500; t <= 3100; t += 100) LevelSample(t, -80),
      for (var t = 3200; t <= 3600; t += 100) LevelSample(t, -15),
    ];
    final paused = scoreFollow('habit', samples);
    final steady = scoreFollow('habit', _steady(800, -15));
    expect(paused, isNotNull);
    expect(paused!.fluency, lessThan(steady!.fluency));
    expect(paused.overall, lessThan(followHintLow));
    expect(paused.hint, '可以再试一次');
  });

  test('响一声静一声交替不会显示读得不错', () {
    final samples = <LevelSample>[
      for (var t = 0; t <= 1600; t += 100) LevelSample(t, t ~/ 100 % 2 == 0 ? -15 : -80),
    ];
    final score = scoreFollow('habit', samples);
    expect(score, isNotNull);
    expect(score!.hint, isNot('读得不错'));
  });

  test('一直嗡远超预期时长时总分低于 60', () {
    final score = scoreFollow('habit', _steady(10000, -15));
    expect(score, isNotNull);
    expect(score!.completeness, 100);
    expect(score.fluency, 0);
    expect(score.overall, lessThan(followHintLow));
    expect(score.hint, '可以再试一次');
  });

  test('没有足够样本时不打分', () {
    expect(scoreFollow('habit', const []), isNull);
    expect(scoreFollow('habit', const [LevelSample(0, -10)]), isNull);
  });

  test('60 到 85 分只提示可以继续，不另设通过线', () {
    expect(followHintText(72), '可以再试，也可以先继续');
    expect(followHintText(60), '可以再试，也可以先继续');
    expect(followHintText(59), '可以再试一次');
    expect(followHintText(85), '读得不错');
  });
}
