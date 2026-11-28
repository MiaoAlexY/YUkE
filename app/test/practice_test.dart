// 词表遮盖、专项练习和消消乐。

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:keyu_app/api.dart';
import 'package:keyu_app/models.dart';
import 'package:keyu_app/practice_rules.dart';
import 'package:keyu_app/screens/match.dart';
import 'package:keyu_app/screens/practice.dart';
import 'package:keyu_app/screens/wordlist.dart';
import 'package:keyu_app/speech.dart';
import 'package:keyu_app/voice.dart';
import 'package:keyu_app/widgets.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic>? practiceBody;
var failPractice = false;

Map<String, Object?> _word(int id, String head, String meaning, List<String> choices, List<String> heads) => {
      'id': id,
      'headword': head,
      'phonetic': '/x/',
      'pos': 'n.',
      'meaning': meaning,
      'syllables': [head],
      'exampleEn': null,
      'exampleCn': null,
      'image': null,
      'choices': choices,
      'headwordChoices': heads,
    };

final _lexicon = {
  'unit': {'id': 1, 'seq': 1, 'title': 'Unit 1'},
  'words': [
    {
      ..._word(1, 'habit', '习惯', ['习惯', '爱好'], ['habit', 'happy']),
      'groupIndex': 0, 'unlocked': true, 'learned': true, 'learnedToday': true, 'due': false,
    },
    {
      ..._word(2, 'apple', '苹果', ['苹果', '习惯'], ['apple', 'habit']),
      'groupIndex': 0, 'unlocked': true, 'learned': false, 'learnedToday': false, 'due': true,
    },
    {'id': 3, 'headword': 'secret', 'groupIndex': 1, 'unlocked': false, 'learned': false, 'learnedToday': false, 'due': false},
  ],
};

final _group = {
  'unit': {'id': 1, 'seq': 1, 'title': 'Unit 1'},
  'index': 0,
  'total': 1,
  'words': [
    _word(1, 'habit', '习惯', ['习惯'], ['habit']),
    _word(2, 'apple', '苹果', ['苹果'], ['apple']),
  ],
  'sentences': <Object>[],
  'questions': <Object>[],
};

http.Client _backend() => MockClient((req) async {
      final path = '${req.method} ${req.url.path}';
      Object? body;
      switch (path) {
        case 'GET /api/units/1/words':
          body = _lexicon;
        case 'GET /api/units/1/groups/0':
          body = _group;
        case 'POST /api/units/1/practice':
          if (failPractice) return http.Response(jsonEncode({'error': '保存失败'}), 500);
          practiceBody = (jsonDecode(req.body) as Map).cast<String, dynamic>();
          body = {'ok': true, 'matchCompleted': practiceBody!['mode'] == 'match'};
        case 'POST /api/words/1/mistake':
        case 'POST /api/words/2/mistake':
          body = {'ok': true};
        default:
          return http.Response(jsonEncode({'error': 'not found $path'}), 404);
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });

Widget _app(Widget home) => AppScope(
      api: Api(client: _backend(), baseUrl: 'http://x'),
      speech: Speech(),
      voice: MemoryVoice(),
      child: MaterialApp(home: home),
    );

Word _w(int id, String head, String meaning) => Word(
      id: id,
      headword: head,
      meaning: meaning,
      syllables: [head],
      choices: [meaning, '其他'],
      headwordChoices: [head, 'other'],
    );

void main() {
  setUp(() {
    practiceBody = null;
    failPractice = false;
  });

  test('消消乐分局与连连看时限和后端口径一致', () {
    expect(matchBoards(0), isEmpty);
    expect(matchBoards(6), [6]);
    expect(matchBoards(7), [6, 1]);
    expect(matchBoards(14), [6, 6, 2]);
    expect(linkTimeLimitSeconds(1), 30);
    expect(linkTimeLimitSeconds(4), 32);
    expect(linkTimeLimitSeconds(14), 112);
  });

  testWidgets('词表可遮盖中文，未解锁的组不展示释义', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(const WordListScreen(unitId: 1)));
    await tester.pumpAndSettle();
    expect(find.textContaining('今日新学 1 · 待复习 1 · 已学 1/2'), findsOneWidget);
    expect(find.text('habit'), findsOneWidget);
    expect(find.text('习惯'), findsOneWidget);
    expect(find.text('secret'), findsNothing);
    expect(find.text('第 2 组'), findsOneWidget);
    expect(find.text('完成上一组后解锁'), findsOneWidget);
    expect(find.text('新学'), findsOneWidget);
    expect(find.text('复习'), findsOneWidget);

    await tester.tap(find.text('遮中文'));
    await tester.pumpAndSettle();
    expect(find.text('习惯'), findsNothing);
    expect(find.text('点击显示'), findsWidgets);
    await tester.tap(find.text('点击显示').first);
    await tester.pumpAndSettle();
    expect(find.text('习惯'), findsOneWidget);

    await tester.tap(find.text('看英选义'));
    await tester.pumpAndSettle();
    expect(find.text('选出正确的中文意思'), findsOneWidget);
    await tester.tap(find.text('不会，直接看答案'));
    await tester.pumpAndSettle();
    expect(find.text('正确答案：习惯'), findsOneWidget);
    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    // 全部范围有两个词，第二题再放弃
    expect(find.text('选出正确的中文意思'), findsOneWidget);
    await tester.tap(find.text('不会，直接看答案'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    expect(find.text('看英选义结束'), findsOneWidget);
    expect(find.text('正确率 0%（0/2）'), findsOneWidget);
    expect(practiceBody?['mode'], 'en2cn');
    expect(practiceBody?['correct'], 0);
    expect(practiceBody?['total'], 2);
    expect(practiceBody?['groupIndex'], isNull);
  });

  testWidgets('看义选英答对后统计正确率', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final word = _w(1, 'habit', '习惯');
    await tester.pumpWidget(_app(DrillScreen(unitId: 1, groupIndex: 0, words: [word], mode: 'cn2en')));
    await tester.pumpAndSettle();
    expect(find.text('选出正确的英文单词'), findsOneWidget);
    await tester.tap(find.text('habit'));
    await tester.pumpAndSettle();
    expect(find.text('答对了！'), findsOneWidget);
    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    expect(find.text('正确率 100%（1/1）'), findsOneWidget);
    expect(practiceBody?['mode'], 'cn2en');
    expect(practiceBody?['groupIndex'], 0);
    expect(practiceBody?['correct'], 1);
  });

  testWidgets('纸笔听写：不会写会揭开，上一个下一个和完成', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(DictationScreen(unitId: 1, words: [_w(1, 'habit', '习惯'), _w(2, 'apple', '苹果')])));
    await tester.pumpAndSettle();
    expect(find.text('请在纸上写下听到的单词'), findsOneWidget);
    expect(find.text('habit'), findsNothing);
    expect(find.text('纸笔听写 · 1/2'), findsOneWidget);

    await tester.tap(find.text('不会写'));
    await tester.pumpAndSettle();
    expect(find.text('habit'), findsOneWidget);
    await tester.tap(find.text('下一个'));
    await tester.pumpAndSettle();
    expect(find.text('纸笔听写 · 2/2'), findsOneWidget);
    expect(find.text('apple'), findsNothing);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('听写结束'), findsOneWidget);
    expect(find.text('写完 1 个 · 不会写 1 个'), findsOneWidget);
    expect(practiceBody?['mode'], 'dictation');
    expect(practiceBody?['correct'], 1);
    expect(practiceBody?['total'], 2);
    expect(practiceBody?['wrong'], 1);
    expect(practiceBody?['groupIndex'], isNull);
  });

  testWidgets('连连看在时限内配对，点错后仍可配对', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(LinkScreen(unitId: 1, groupIndex: 0, words: [_w(1, 'habit', '习惯'), _w(2, 'apple', '苹果')])));
    await tester.pump();
    expect(find.textContaining('剩余 30 秒'), findsOneWidget);

    await tester.tap(find.text('提示'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));

    await tester.tap(find.text('habit'));
    await tester.pump();
    await tester.tap(find.text('苹果'));
    await tester.pump();
    expect(find.text('habit'), findsOneWidget);

    await tester.tap(find.text('habit'));
    await tester.pump();
    await tester.tap(find.text('习惯'));
    await tester.pump();
    expect(find.text('habit'), findsNothing);
    await tester.tap(find.text('apple'));
    await tester.pump();
    await tester.tap(find.text('苹果'));
    await tester.pump();
    await tester.pump();

    expect(find.text('连连看结束'), findsOneWidget);
    expect(find.text('配对 2/2'), findsOneWidget);
    expect(find.text('点错 1 次'), findsOneWidget);
    expect(practiceBody?['mode'], 'link');
    expect(practiceBody?['correct'], 2);
    expect(practiceBody?['wrong'], 1);
  });

  testWidgets('消消乐消除本组全部词后记完成', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(MatchScreen(unitId: 1, index: 0)));
    await tester.pumpAndSettle();
    expect(find.text('第 1/1 局 · 点英文和对应的中文'), findsOneWidget);

    await tester.tap(find.text('habit'));
    await tester.pump();
    await tester.tap(find.text('苹果'));
    await tester.pumpAndSettle();
    expect(find.text('habit'), findsOneWidget);

    await tester.tap(find.text('habit'));
    await tester.pump();
    await tester.tap(find.text('习惯'));
    await tester.pumpAndSettle();
    expect(find.text('habit'), findsNothing);
    await tester.tap(find.text('apple'));
    await tester.pump();
    await tester.tap(find.text('苹果'));
    await tester.pumpAndSettle();

    expect(find.text('本组消消乐完成'), findsOneWidget);
    expect(find.text('消除 2 个词'), findsOneWidget);
    expect(find.text('点错 1 次'), findsOneWidget);
    expect(practiceBody?['mode'], 'match');
    expect(practiceBody?['cleared'], true);
    expect(practiceBody?['correct'], 2);
    expect(practiceBody?['total'], 2);
    expect(practiceBody?['groupIndex'], 0);
    expect(practiceBody?['wrong'], 1);
  });

  testWidgets('专项练习提交失败不算完成', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    failPractice = true;
    await tester.pumpWidget(_app(DrillScreen(unitId: 1, groupIndex: 0, words: [_w(1, 'habit', '习惯')], mode: 'en2cn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('习惯'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    expect(find.text('结果没有保存'), findsOneWidget);
    expect(find.text('看英选义结束'), findsNothing);
  });

  testWidgets('消消乐提交失败不算完成', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    failPractice = true;
    await tester.pumpWidget(_app(MatchScreen(unitId: 1, index: 0)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('habit'));
    await tester.pump();
    await tester.tap(find.text('习惯'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('apple'));
    await tester.pump();
    await tester.tap(find.text('苹果'));
    await tester.pumpAndSettle();
    expect(find.text('结果没有保存'), findsOneWidget);
    expect(find.text('本组消消乐完成'), findsNothing);
  });
}
