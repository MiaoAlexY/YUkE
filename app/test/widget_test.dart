// 学生端流程测试：模拟后端，从首页一路走完一组单词并打卡。

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:keyu_app/api.dart';
import 'package:keyu_app/main.dart';
import 'package:keyu_app/models.dart';
import 'package:keyu_app/screens/exercises.dart';
import 'package:keyu_app/speech.dart';
import 'package:keyu_app/voice.dart';
import 'package:keyu_app/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _group = {
  'unit': {'id': 1, 'seq': 1, 'title': 'Unit 1'},
  'index': 0,
  'total': 1,
  'words': [
    {
      'id': 7, 'key': 'w', 'headword': 'habit', 'phonetic': '/ˈhæbɪt/', 'pos': 'n.', 'meaning': '习惯',
      'syllables': ['hab', 'it'], 'exampleEn': 'Reading is a good habit.', 'exampleCn': '阅读是个好习惯。', 'image': null,
      'choices': ['爱好', '习惯', '假期', '房子'],
    },
  ],
  'sentences': [
    {'id': 3, 'wordId': 7, 'before': 'It is a healthy ', 'answer': 'habit', 'after': '.', 'translation': '这是个健康的习惯。',
      'explanation': 'habit 是习惯。'},
  ],
  'questions': [
    {'id': 5, 'wordId': 7, 'type': 'choice', 'stem': 'Develop good ______.', 'options': ['habits', 'hobbies']},
  ],
};

final calls = <String>[];

/// 模拟后端保存的进度，null 表示没有
Map<String, Object>? savedResume;

/// 模拟后端收到的埋点
final events = <Map<String, dynamic>>[];

http.Client fakeBackend() => MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      Object? body;
      switch ('${req.method} ${req.url.path}') {
        case 'GET /api/me':
          body = {
            'user': {'id': 1, 'nickname': '小明', 'accent': 'us'},
            'stats': {'streak': 0, 'checkedInToday': false, 'learnedWords': 0, 'dueReviews': 0, 'wrongQuestions': 0},
          };
        case 'GET /api/plan':
          body = {
            'tier': 'standard',
            'provisional': true,
            'note': '各档数字暂定',
            'tiers': [
              {'id': 'easy', 'label': '轻松', 'words': 7, 'lines': 2},
              {'id': 'standard', 'label': '标准', 'words': 14, 'lines': 4},
              {'id': 'advanced', 'label': '进阶', 'words': 28, 'lines': 8},
            ],
            'today': {'wordsLearned': 0, 'linesFollowed': 0, 'wordsTarget': 14, 'linesTarget': 4, 'dueReviews': 0},
          };
        case 'GET /api/textbooks':
          body = [
            {'id': 1, 'code': 's', 'name': '示例词书', 'units': [
              {'id': 1, 'seq': 1, 'title': 'Unit 1', 'wordCount': 1, 'groupCount': 1, 'completedGroups': 0},
            ]},
          ];
        case 'GET /api/units/1/groups':
          body = {
            'unit': {'id': 1, 'seq': 1, 'title': 'Unit 1'},
            'groups': [{'index': 0, 'size': 1, 'completed': false, 'unlocked': true, 'preview': ['habit']}],
          };
        case 'GET /api/units/1/groups/0':
          body = {..._group, 'resume': savedResume};
        case 'PUT /api/units/1/groups/0/progress':
          savedResume = (jsonDecode(req.body) as Map).cast<String, Object>();
          body = {'ok': true};
        case 'DELETE /api/units/1/groups/0/progress':
          savedResume = null;
          return http.Response('', 204);
        case 'POST /api/questions/5/answer':
          final picked = (jsonDecode(req.body) as Map)['answer'];
          body = {'correct': picked == 'habits', 'answer': 'habits', 'analysis': 'develop habits 养成习惯'};
        case 'POST /api/units/1/groups/0/complete':
          body = {'streak': 1, 'nextIndex': null};
        case 'POST /api/events':
          events.add((jsonDecode(req.body) as Map).cast<String, dynamic>());
          body = {'ok': true};
        case 'POST /api/words/7/mistake':
          body = {'ok': true};
        default:
          return http.Response(jsonEncode({'error': 'not found'}), 404);
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });

/// 点击第一个可用的、文字为 [label] 的 FilledButton.tonal（字母块可能重复）
Future<void> tapTile(WidgetTester tester, String label) async {
  final buttons = find.widgetWithText(FilledButton, label).evaluate().map((e) => e.widget as FilledButton);
  final idx = buttons.toList().indexWhere((b) => b.onPressed != null);
  expect(idx, isNonNegative, reason: '找不到可点的块 $label');
  await tester.tap(find.widgetWithText(FilledButton, label).at(idx));
  await tester.pump();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    calls.clear();
    events.clear();
    savedResume = null;
  });

  testWidgets('中途退出后接着上次进度继续，也可以从头开始', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'keyu.token': 't'});
    // 上次学到课外原句。顺序是学、读、选、拆、拼、写、原句、真题，共 8 步
    savedResume = {'step': 6, 'stepCount': 8, 'correct': 3, 'answered': 4};

    await tester.pumpWidget(KeyuApp(api: Api(client: fakeBackend(), baseUrl: 'http://x'), speech: Speech(), voice: MemoryVoice()));
    await tester.pumpAndSettle();
    await tapText(tester, 'Unit 1');
    await tapText(tester, '开始学习');

    expect(find.text('读一读课外原句'), findsOneWidget);
    expect(find.textContaining('已接着上次的进度继续'), findsOneWidget);

    await tester.tap(find.text('从头开始'));
    await tester.pumpAndSettle();
    expect(calls, contains('DELETE /api/units/1/groups/0/progress'));
    expect(find.text('记住了，去练习'), findsOneWidget);

    // 走一步后进度从 1 重新记起
    await tapText(tester, '记住了，去练习');
    expect(savedResume, {'step': 1, 'stepCount': 8, 'correct': 0, 'answered': 0});
    await tester.pump(const Duration(seconds: 6)); // 等提示条消失
  });

  testWidgets('走完一组：学 → 选 → 拆 → 拼 → 写 → 原句 → 真题 → 打卡', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'keyu.token': 't'});

    await tester.pumpWidget(KeyuApp(api: Api(client: fakeBackend(), baseUrl: 'http://x'), speech: Speech(), voice: MemoryVoice()));
    await tester.pumpAndSettle();
    expect(find.text('你好，小明'), findsOneWidget);

    await tapText(tester, 'Unit 1');
    expect(find.text('今日任务：第 1 组 · 1 个词'), findsOneWidget);
    await tapText(tester, '开始学习');

    // 学
    expect(find.text('hab'), findsOneWidget);
    await tapText(tester, '记住了，去练习');

    // 读：不评分，麦克风可不用，直接继续
    expect(find.text('跟读这个单词'), findsOneWidget);
    await tapText(tester, '继续');

    // 选：先选错，再看反馈
    await tapText(tester, '爱好');
    expect(find.text('正确答案：习惯'), findsOneWidget);
    expect(calls, contains('POST /api/words/7/mistake'));
    await tapText(tester, '继续');

    // 拆
    expect(find.text('听发音，按顺序点出音节'), findsOneWidget);
    await tapTile(tester, 'hab');
    await tapTile(tester, 'it');
    await tester.pumpAndSettle();
    expect(find.text('答对了！'), findsOneWidget);
    await tapText(tester, '继续');

    // 拼
    for (final ch in 'habit'.split('')) {
      await tapTile(tester, ch);
    }
    await tester.pumpAndSettle();
    expect(find.text('答对了！'), findsOneWidget);
    await tapText(tester, '继续');

    // 写：用助拼键盘
    expect(find.text('写出这个单词'), findsOneWidget);
    for (final ch in 'habit'.split('')) {
      await tester.tap(find.descendant(of: find.byType(InkWell), matching: find.text(ch)).first);
      await tester.pump();
    }
    await tapText(tester, '提交');
    expect(find.text('答对了！'), findsOneWidget);
    await tapText(tester, '继续');

    // 课外原句：AI 讲解 → 填空（切到系统键盘输入，大小写不敏感）
    await tapText(tester, 'AI 讲解');
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('habit 是习惯。'), findsOneWidget);
    await tapText(tester, '去填空');
    await tapText(tester, '切换系统键盘');
    await tester.enterText(find.byType(TextField), ' Habit ');
    await tapText(tester, '提交');
    expect(find.text('答对了！'), findsOneWidget);
    await tapText(tester, '继续');

    // 真题
    await tapText(tester, 'habits');
    expect(find.textContaining('develop habits'), findsOneWidget);
    await tapText(tester, '继续');

    // 每走完一步都保存了进度（8 步，最后一步完成即打卡，不再保存）
    expect(calls.where((c) => c == 'PUT /api/units/1/groups/0/progress').length, 7);

    // 每一步都上报了埋点：类型、对错与用时。读不评分
    expect(events.map((e) => e['kind']), ['learn', 'read', 'choose', 'split', 'spell', 'write', 'sentence', 'question']);
    expect(events.map((e) => e['correct']), [null, null, false, true, true, true, true, true]);
    expect(events.every((e) => e['wordId'] == 7 && e['durationMs'] is int && e['step'] is int), isTrue);

    // 打卡，并解锁本组消消乐
    expect(find.text('今日打卡成功！'), findsOneWidget);
    expect(find.text('玩本组消消乐'), findsOneWidget);
    expect(find.textContaining('答对 5/6'), findsOneWidget);
    expect(calls, contains('POST /api/units/1/groups/0/complete'));
    await tester.pump(const Duration(seconds: 2)); // 等撒花动画结束
  });

  testWidgets('短语拼写：空格不做成字母块，自动补在拼出的部分里', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    bool? result;
    final word = Word(id: 9, headword: 'with ease', meaning: '轻而易举地', syllables: [], choices: []);
    await tester.pumpWidget(AppScope(
      api: Api(client: fakeBackend(), baseUrl: 'http://x'),
      speech: Speech(),
      voice: MemoryVoice(),
      child: MaterialApp(home: Scaffold(body: SingleChildScrollView(
        child: TileStep(word: word, mode: TileMode.letters, onDone: (ok) => result = ok),
      ))),
    ));
    await tester.pump();

    // 8 个字母 + 2 个干扰字母，没有空格块
    final tiles = find.byType(FilledButton).evaluate().map((e) => ((e.widget as FilledButton).child as Text).data);
    expect(tiles.length, 10);
    expect(tiles.contains(' '), isFalse);

    for (final ch in 'with'.split('')) {
      await tapTile(tester, ch);
    }
    expect(find.text('with '), findsOneWidget);
    for (final ch in 'ease'.split('')) {
      await tapTile(tester, ch);
    }
    await tester.pumpAndSettle();
    expect(find.text('with ease'), findsOneWidget);
    expect(find.text('答对了！'), findsOneWidget);
    await tapText(tester, '继续');
    expect(result, isTrue);
  });
}
