// 逐词跟读、课文遮盖跟读、学习计划难度档。

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:keyu_app/api.dart';
import 'package:keyu_app/follow_score.dart';
import 'package:keyu_app/main.dart';
import 'package:keyu_app/screens/follow.dart';
import 'package:keyu_app/screens/passage.dart';
import 'package:keyu_app/speech.dart';
import 'package:keyu_app/voice.dart';
import 'package:keyu_app/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _tier = 'standard';
final _followed = <int>[];

Map<String, Object?> _planBody() {
  final targets = {'easy': [7, 2], 'standard': [14, 4], 'advanced': [28, 8]};
  final pair = targets[_tier]!;
  return {
    'tier': _tier,
    'provisional': true,
    'note': '各档数字暂定',
    'tiers': [
      {'id': 'easy', 'label': '轻松', 'words': 7, 'lines': 2},
      {'id': 'standard', 'label': '标准', 'words': 14, 'lines': 4},
      {'id': 'advanced', 'label': '进阶', 'words': 28, 'lines': 8},
    ],
    'today': {
      'wordsLearned': 0, 'linesFollowed': _followed.toSet().length,
      'wordsTarget': pair[0], 'linesTarget': pair[1], 'dueReviews': 0,
    },
  };
}

http.Client _backend() => MockClient((req) async {
      final path = '${req.method} ${req.url.path}';
      Object? body;
      switch (path) {
        case 'GET /api/me':
          body = {
            'user': {'id': 1, 'nickname': '小明', 'accent': 'us'},
            'stats': {'streak': 0, 'checkedInToday': false, 'learnedWords': 0, 'dueReviews': 0, 'wrongQuestions': 0},
          };
        case 'GET /api/textbooks':
          body = [
            {'id': 1, 'code': 's', 'name': '示例词书', 'units': [
              {'id': 1, 'seq': 1, 'title': 'Unit 1', 'wordCount': 1, 'groupCount': 1, 'completedGroups': 0},
            ]},
          ];
        case 'GET /api/plan':
          body = _planBody();
        case 'PATCH /api/plan':
          _tier = (jsonDecode(req.body) as Map)['tier'] as String;
          body = _planBody();
        case 'GET /api/units/1/groups':
          body = {
            'unit': {'id': 1, 'seq': 1, 'title': 'Unit 1'},
            'groups': [{'index': 0, 'size': 1, 'completed': false, 'unlocked': true, 'preview': ['habit']}],
          };
        case 'GET /api/units/1/passages':
          body = {
            'unit': {'id': 1, 'seq': 1, 'title': 'Unit 1'},
            'notice': '未获教材授权前，这里只应出现原创示例，不要放入课文原文。',
            'passages': [
              {
                'key': 'sample-u1-demo',
                'title': '示例短文：怎么记住一个词',
                'note': '原创示例，非教材原文。',
                'lines': [
                  {'seq': 1, 'en': 'Hear it, then say it.', 'cn': '先听，再说。'},
                  {'seq': 2, 'en': 'Short practice helps.', 'cn': '短练有用。'},
                ],
              },
              {
                'key': 'sample-u1-b',
                'title': '第二篇',
                'note': '原创示例',
                'lines': [
                  {'seq': 1, 'en': 'Second passage line.', 'cn': '第二篇。'},
                ],
              },
            ],
          };
        case 'POST /api/units/1/follow':
          _followed.add((jsonDecode(req.body) as Map)['seq'] as int);
          body = {'ok': true};
        default:
          return http.Response(jsonEncode({'error': 'not found $path'}), 404);
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });

class HoldVoice extends MemoryVoice {
  HoldVoice(this.hold);
  final Completer<void> hold;
  int stops = 0;

  @override
  Future<void> start() async {
    await hold.future;
    await super.start();
  }

  @override
  Future<String?> stop() async {
    stops++;
    return super.stop();
  }
}

class SlowStopVoice extends MemoryVoice {
  int stops = 0;

  @override
  Future<String?> stop() async {
    stops++;
    await Future<void>.delayed(const Duration(milliseconds: 40));
    return super.stop();
  }
}

Widget _box(Widget home, Voice voice) => AppScope(
      api: Api(client: _backend(), baseUrl: 'http://x'),
      speech: Speech(),
      voice: voice,
      child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: home))),
    );

void _noop() {}

void main() {
  setUp(() {
    _tier = 'standard';
    _followed.clear();
  });

  testWidgets('跟读可以录音并回放；没采到音量时不打分', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final voice = MemoryVoice();
    var continued = false;
    await tester.pumpWidget(_box(ReadStep(word: 'habit', onDone: () => continued = true), voice));
    await tester.pumpAndSettle();
    expect(find.text('跟读这个单词'), findsOneWidget);
    expect(find.textContaining('录音只留在这台设备上'), findsOneWidget);

    await tester.tap(find.text('开始录音'));
    await tester.pump();
    expect(voice.recording, isTrue);
    await tester.tap(find.text('停止录音'));
    await tester.pumpAndSettle();
    expect(voice.recording, isFalse);
    expect(find.textContaining('没采到音量'), findsOneWidget);
    expect(find.textContaining('本地估算'), findsNothing);
    await tester.tap(find.text('听我的发音'));
    await tester.pumpAndSettle();
    expect(voice.lastPlayed, 'mem-1');
    await tester.tap(find.text('继续'));
    await tester.pump();
    expect(continued, isTrue);
  });

  testWidgets('有声音时给出本地估算分，仍然可以继续', (tester) async {
    tester.view.physicalSize = const Size(1200, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final voice = MemoryVoice(script: [for (var t = 0; t <= 800; t += 100) LevelSample(t, -15)]);
    var continued = false;
    await tester.pumpWidget(_box(ReadStep(word: 'habit', onDone: () => continued = true), voice));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始录音'));
    await tester.pump();
    await tester.tap(find.text('停止录音'));
    await tester.pumpAndSettle();
    expect(find.textContaining('本地估算'), findsOneWidget);
    expect(find.text('准确度暂不评估'), findsOneWidget);
    expect(find.text('读得不错'), findsOneWidget);
    expect(find.text('继续'), findsOneWidget);
    await tester.tap(find.text('继续'));
    await tester.pump();
    expect(continued, isTrue);
  });

  testWidgets('几乎没出声时提示再试，但不拦住继续', (tester) async {
    tester.view.physicalSize = const Size(1200, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final voice = MemoryVoice(script: [for (var t = 0; t <= 800; t += 100) LevelSample(t, -80)]);
    await tester.pumpWidget(_box(ReadStep(word: 'habit', onDone: () {}), voice));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始录音'));
    await tester.pump();
    await tester.tap(find.text('停止录音'));
    await tester.pumpAndSettle();
    expect(find.text('可以再试一次'), findsOneWidget);
    expect(find.text('继续'), findsOneWidget);
  });

  testWidgets('授权还没回来就继续，离开后不会接着录', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final hold = Completer<void>();
    final voice = HoldVoice(hold);
    var dones = 0;
    await tester.pumpWidget(_box(ReadStep(word: 'habit', onDone: () => dones++), voice));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始录音'));
    await tester.pump();
    expect(voice.recording, isFalse);
    expect(voice.stops, 0);
    await tester.tap(find.text('继续'));
    await tester.pump();
    expect(dones, 1);
    expect(voice.stops, greaterThan(0));
    hold.complete();
    await tester.pump();
    await tester.pump();
    expect(voice.recording, isFalse);
    expect(dones, 1);
  });

  testWidgets('正在录音时返回会停止', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final voice = MemoryVoice();
    await tester.pumpWidget(AppScope(
      api: Api(client: _backend(), baseUrl: 'http://x'),
      speech: Speech(),
      voice: voice,
      child: MaterialApp(home: Builder(builder: (ctx) => Scaffold(
        body: FilledButton(
          onPressed: () => Navigator.of(ctx).push(MaterialPageRoute<void>(
            builder: (_) => Scaffold(appBar: AppBar(title: const Text('跟读')), body: ReadStep(word: 'habit', onDone: _noop)),
          )),
          child: const Text('打开'),
        ),
      ))),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始录音'));
    await tester.pump();
    expect(voice.recording, isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(voice.recording, isFalse);
  });

  testWidgets('连点继续只前进一步', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final voice = SlowStopVoice();
    var dones = 0;
    await tester.pumpWidget(_box(ReadStep(word: 'habit', onDone: () => dones++), voice));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始录音'));
    await tester.pump();
    await tester.tap(find.text('继续'));
    await tester.pump();
    await tester.tap(find.text('继续'));
    await tester.pump(const Duration(milliseconds: 80));
    expect(dones, 1);
  });

  testWidgets('麦克风不可用时仍可继续', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var continued = false;
    await tester.pumpWidget(_box(ReadStep(word: 'habit', onDone: () => continued = true), MemoryVoice(allow: false)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始录音'));
    await tester.pumpAndSettle();
    expect(find.textContaining('麦克风不可用'), findsOneWidget);
    await tester.tap(find.text('继续'));
    await tester.pump();
    expect(continued, isTrue);
  });

  testWidgets('课文可遮盖中文，并逐句跟读', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AppScope(
      api: Api(client: _backend(), baseUrl: 'http://x'),
      speech: Speech(),
      voice: MemoryVoice(),
      child: const MaterialApp(home: PassageScreen(unitId: 1, title: 'Unit 1')),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('原创示例'), findsWidgets);
    expect(find.text('Hear it, then say it.'), findsOneWidget);
    expect(find.text('先听，再说。'), findsOneWidget);

    await tester.tap(find.text('遮中文'));
    await tester.pumpAndSettle();
    expect(find.text('先听，再说。'), findsNothing);
    expect(find.textContaining('中文已遮盖'), findsOneWidget);

    await tester.tap(find.text('读完这句'));
    await tester.pumpAndSettle();
    expect(_followed, [1]);
    expect(find.text('Short practice helps.'), findsOneWidget);
    await tester.tap(find.text('读完这篇'));
    await tester.pumpAndSettle();
    expect(find.textContaining('都跟过了'), findsOneWidget);
    expect(_followed, [1, 2]);
    await tester.ensureVisible(find.text('第二篇'));
    await tester.tap(find.text('第二篇'));
    await tester.pumpAndSettle();
    expect(find.text('Second passage line.'), findsOneWidget);
  });

  testWidgets('首页可以切换暂定的难度档', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'keyu.token': 't'});
    await tester.pumpWidget(KeyuApp(api: Api(client: _backend(), baseUrl: 'http://x'), speech: Speech(), voice: MemoryVoice()));
    await tester.pumpAndSettle();
    expect(find.textContaining('单词 0/14'), findsOneWidget);
    expect(find.textContaining('跟读 0/4'), findsOneWidget);
    await tester.tap(find.text('调整难度'));
    await tester.pumpAndSettle();
    expect(find.textContaining('还没最终确定'), findsOneWidget);
    await tester.tap(find.textContaining('轻松 · 每天'));
    await tester.pumpAndSettle();
    expect(_tier, 'easy');
    expect(find.textContaining('单词 0/7'), findsOneWidget);
    expect(find.textContaining('跟读 0/2'), findsOneWidget);
  });
}
