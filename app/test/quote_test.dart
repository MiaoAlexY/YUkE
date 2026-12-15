// 金句闯关：入口、跟读、填空、无提示背诵，以及麦克风不可用时的文本填空。

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:keyu_app/api.dart';
import 'package:keyu_app/follow_score.dart';
import 'package:keyu_app/quote_rules.dart';
import 'package:keyu_app/screens/quote.dart';
import 'package:keyu_app/screens/unit.dart';
import 'package:keyu_app/speech.dart';
import 'package:keyu_app/voice.dart';
import 'package:keyu_app/widgets.dart';
import 'package:material_ui/material_ui.dart';

const _plain = 'Keep a habit every day.';
const _translation = '每天保持一个习惯。';

final _posts = <Map<String, dynamic>>[];

Map<String, dynamic> _quoteBody() => {
      'notice': '这些句子是原创示例，不是教材原文。分数是暂代，不是正式语音评测分。',
      'unlockNote': '本次不发学币，也不据此解锁模块四。',
      'provisional': true,
      'quotes': [
        {
          'key': 'q1',
          'seq': 1,
          'text': 'Keep a [[habit]] every day.',
          'plain': _plain,
          'translation': _translation,
          'note': '原创示例，非教材原文。',
        },
      ],
      'progress': <Object?>[],
    };

Map<String, dynamic> _decide(Map<String, dynamic> body) {
  if (body.containsKey('audio') || body.containsKey('samples') || body.containsKey('recording')) {
    throw StateError('录音不该上传');
  }
  final degraded = body['degraded'] == true;
  final stage = body['stage'] as String;
  bool filled() {
    if (stage == 'recite') {
      return (body['text'] as String?)?.trim().toLowerCase() == _plain.toLowerCase();
    }
    final blanks = (body['blanks'] as List?)?.cast<String>() ?? const [];
    return blanks.length == 1 && blanks.single.trim().toLowerCase() == 'habit';
  }

  Map<String, dynamic> decision({
    required bool advance,
    required String outcome,
    required String message,
    int? localScore,
  }) =>
      {
        'advance': advance,
        'outcome': outcome,
        'provisional': true,
        'official': false,
        'unlocksModule4': false,
        'coins': null,
        'message': message,
        'localScore': localScore,
      };

  if (degraded) {
    if (filled()) {
      return decision(
        advance: true,
        outcome: 'degraded',
        message: '已用文本填空完成，记为「降级完成」（暂定）。是否计为通过、是否解锁模块四，还待确认。',
      );
    }
    return decision(advance: false, outcome: 'text_wrong', message: '还没对上，再试一次。');
  }
  if (stage == 'cloze' && body['blanks'] != null) {
    return filled()
        ? decision(advance: true, outcome: 'text_ok', message: '填对了。这是打字比对，不是正式语音评测分。')
        : decision(advance: false, outcome: 'text_wrong', message: '还没对上，再试一次。');
  }
  if (stage == 'recite' && body['text'] != null) {
    return filled()
        ? decision(advance: true, outcome: 'text_ok', message: '原句打对了。这是打字比对，不是正式语音评测分。')
        : decision(advance: false, outcome: 'text_wrong', message: '还没对上，再试一次。');
  }
  final score = body['localScore'];
  if (score is! int) {
    return decision(advance: false, outcome: 'retry', message: '这次没有可参考的音量。可以再录一次，或在环境嘈杂时改用文本填空。');
  }
  if (score < 60) return decision(advance: false, outcome: 'retry', message: '再试一次', localScore: score);
  if (score >= 85) {
    return decision(
      advance: true,
      outcome: 'provisional_high',
      message: '通关成功。这是本机音量暂代分，不是正式语音评测，本次不发学币。',
      localScore: score,
    );
  }
  if (body['midChoice'] == 'skip') {
    return decision(
      advance: true,
      outcome: 'provisional_skip',
      message: '已选择先过（暂定）。60–85 分是否算通关、是否发学币，还待确认。',
      localScore: score,
    );
  }
  return decision(
    advance: false,
    outcome: 'choose',
    message: '可以再试一次，或先过。60–85 分是否算通关、是否发学币，还待确认。',
    localScore: score,
  );
}

http.Client _backend() => MockClient((req) async {
      final path = '${req.method} ${req.url.path}';
      if (path == 'GET /api/units/1/groups') {
        return http.Response(jsonEncode({
          'unit': {'id': 1, 'seq': 1, 'title': 'Unit 1'},
          'groups': [
            {'index': 0, 'size': 2, 'completed': true, 'unlocked': true, 'preview': ['habit'], 'matchCompleted': false},
            {'index': 1, 'size': 2, 'completed': false, 'unlocked': true, 'preview': ['create'], 'matchCompleted': false},
          ],
        }), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      if (path == 'GET /api/units/1/quotes') {
        return http.Response(jsonEncode(_quoteBody()), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      if (path == 'POST /api/units/1/quotes/q1') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        _posts.add(body);
        return http.Response(jsonEncode(_decide(body)), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return http.Response(jsonEncode({'error': 'not found $path'}), 404);
    });

class FixedScorer implements FollowScorer {
  FixedScorer(this.overall);
  final int overall;

  @override
  String get id => 'fixed';

  @override
  FollowScore? score(String target, List<LevelSample> samples) {
    if (samples.length < 2) return null;
    return FollowScore(overall: overall, completeness: overall, fluency: overall, hint: followHintText(overall));
  }
}

Widget _app(Widget home, {required Voice voice, FollowScorer? scorer}) => AppScope(
      api: Api(client: _backend(), baseUrl: 'http://x'),
      speech: Speech(),
      voice: voice,
      scorer: scorer ?? const LocalEnergyScorer(),
      child: MaterialApp(home: home),
    );

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _tap(WidgetTester tester, String text) async {
  final found = find.text(text);
  await tester.ensureVisible(found.last);
  await tester.tap(found.last);
  await tester.pumpAndSettle();
}

void main() {
  setUp(_posts.clear);

  test('挖空、关卡名和进度续关', () {
    final parsed = parseQuoteText('She [[discovered]] a [[patient]] way.');
    expect(parsed.forms, ['discovered', 'patient']);
    expect(parsed.plain, 'She discovered a patient way.');
    expect(quoteStageTitle(QuoteStage.shadow), '第一关 · 跟读');
    expect(quoteStageTitle(QuoteStage.cloze), '第二关 · 填空背诵');
    expect(quoteStageTitle(QuoteStage.recite), '第三关 · 无提示背诵');
    final mid = resumeQuotes(['a', 'b'], {'a/shadow'});
    expect(mid.finished, isFalse);
    expect(mid.sentence, 0);
    expect(mid.stage, QuoteStage.cloze);
    final done = resumeQuotes(['a'], {'a/shadow', 'a/cloze', 'a/recite'});
    expect(done.finished, isTrue);
  });

  testWidgets('学完的分组能进入金句闯关，没学完的不能', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(const UnitScreen(unitId: 1, title: 'Unit 1'), voice: MemoryVoice()));
    await tester.pumpAndSettle();
    expect(find.text('金句闯关'), findsOneWidget);
    await _tap(tester, '金句闯关');
    expect(find.text('第一关 · 跟读'), findsOneWidget);
    expect(find.text('非正式评测'), findsOneWidget);
    expect(find.textContaining('不是教材原文'), findsWidgets);
  });

  testWidgets('跟读、填空、无提示背诵可以依次走完，分数标明暂代', (tester) async {
    _tall(tester);
    final voice = MemoryVoice(script: const [LevelSample(0, -20), LevelSample(120, -16)]);
    await tester.pumpWidget(_app(
      const QuoteScreen(unitId: 1, title: 'Unit 1'),
      voice: voice,
      scorer: FixedScorer(92),
    ));
    await tester.pumpAndSettle();
    expect(find.text('第一关 · 跟读'), findsOneWidget);
    expect(find.text(_plain), findsOneWidget);
    expect(find.textContaining('不是正式语音评测'), findsWidgets);

    await tester.tap(find.text('开始录音'));
    await tester.pump();
    expect(find.byKey(const ValueKey('volume-wave')), findsOneWidget);
    await tester.tap(find.text('停止录音'));
    await tester.pumpAndSettle();
    expect(find.textContaining('通关成功'), findsOneWidget);
    expect(find.textContaining('暂代分 92'), findsOneWidget);
    expect(find.text('不是正式语音评测分。'), findsOneWidget);
    expect(_posts.single['stage'], 'shadow');
    expect(_posts.single.containsKey('audio'), isFalse);
    expect(_posts.single.containsKey('samples'), isFalse);

    await _tap(tester, '下一关');
    expect(find.text('第二关 · 填空背诵'), findsOneWidget);
    expect(find.text(_plain), findsNothing);
    await tester.enterText(find.byType(TextField), 'Habit');
    await _tap(tester, '核对');
    expect(find.textContaining('填对了'), findsOneWidget);
    expect(_posts.last['blanks'], ['Habit']);

    await _tap(tester, '下一关');
    expect(find.text('第三关 · 无提示背诵'), findsOneWidget);
    expect(find.text(_plain), findsNothing);
    expect(find.text(_translation), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  KEEP A HABIT EVERY DAY. ');
    await _tap(tester, '核对');
    expect(find.textContaining('原句打对了'), findsOneWidget);
    expect(find.text(_plain), findsOneWidget);

    await _tap(tester, '完成');
    expect(find.textContaining('三关都走完了'), findsOneWidget);
    expect(find.textContaining('不发学币'), findsWidgets);
    expect(find.textContaining('不解锁'), findsWidgets);
    expect(_posts.map((p) => p['stage']), ['shadow', 'cloze', 'recite']);
  });

  testWidgets('麦克风不可用时三关都改文本填空，并标明降级完成是暂定', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(
      const QuoteScreen(unitId: 1, title: 'Unit 1'),
      voice: MemoryVoice(allow: false),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始录音'));
    await tester.pumpAndSettle();
    expect(find.textContaining('麦克风不可用'), findsOneWidget);
    expect(find.text(_plain), findsNothing);
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'habit');
    await _tap(tester, '核对');
    expect(find.textContaining('降级完成'), findsOneWidget);
    expect(_posts.single['degraded'], isTrue);
    expect(_posts.single.containsKey('audio'), isFalse);

    await _tap(tester, '下一关');
    expect(find.text('第二关 · 填空背诵'), findsOneWidget);
    expect(find.text('开始录音'), findsNothing);
    await tester.enterText(find.byType(TextField), 'habit');
    await _tap(tester, '核对');
    expect(_posts.last['stage'], 'cloze');
    expect(_posts.last['degraded'], isTrue);

    await _tap(tester, '下一关');
    expect(find.text('第三关 · 无提示背诵'), findsOneWidget);
    expect(find.text(_plain), findsNothing);
    await tester.enterText(find.byType(TextField), _plain);
    await _tap(tester, '核对');
    expect(find.textContaining('降级完成'), findsWidgets);
    await _tap(tester, '完成');
    expect(find.textContaining('降级完成'), findsWidgets);
    expect(find.textContaining('暂定'), findsWidgets);
    expect(_posts.map((p) => p['stage']), ['shadow', 'cloze', 'recite']);
    expect(_posts.every((p) => p['degraded'] == true), isTrue);
  });

  testWidgets('环境太吵可以改成文本填空', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(const QuoteScreen(unitId: 1, title: 'Unit 1'), voice: MemoryVoice()));
    await tester.pumpAndSettle();
    await _tap(tester, '环境太吵，改用文本填空');
    expect(find.textContaining('环境嘈杂'), findsOneWidget);
    expect(find.text('开始录音'), findsNothing);
    await tester.enterText(find.byType(TextField), 'habit');
    await _tap(tester, '核对');
    expect(_posts.single['degraded'], isTrue);
    expect(find.textContaining('降级完成'), findsOneWidget);
  });

  testWidgets('60 到 85 分可以再试或先过，低于 60 分不能进入下一关', (tester) async {
    _tall(tester);
    final voice = MemoryVoice(script: const [LevelSample(0, -20), LevelSample(100, -20)]);
    await tester.pumpWidget(_app(
      const QuoteScreen(unitId: 1, title: 'Unit 1'),
      voice: voice,
      scorer: FixedScorer(72),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始录音'));
    await tester.pump();
    await tester.tap(find.text('停止录音'));
    await tester.pumpAndSettle();
    expect(find.textContaining('可以再试一次，或先过'), findsOneWidget);
    expect(find.text('下一关'), findsNothing);
    await _tap(tester, '先过（暂定）');
    expect(find.textContaining('已选择先过（暂定）'), findsOneWidget);
    expect(find.text('下一关'), findsOneWidget);
    expect(_posts.last['midChoice'], 'skip');
    expect(_posts.last['localScore'], 72);
  });

  testWidgets('低于 60 分只提示再试', (tester) async {
    _tall(tester);
    final voice = MemoryVoice(script: const [LevelSample(0, -80), LevelSample(100, -80)]);
    await tester.pumpWidget(_app(
      const QuoteScreen(unitId: 1, title: 'Unit 1'),
      voice: voice,
      scorer: FixedScorer(40),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始录音'));
    await tester.pump();
    await tester.tap(find.text('停止录音'));
    await tester.pumpAndSettle();
    expect(find.text('再试一次'), findsOneWidget);
    expect(find.text('先过（暂定）'), findsNothing);
    expect(find.text('下一关'), findsNothing);
  });
}
