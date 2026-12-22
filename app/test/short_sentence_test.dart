// 课本短句练习：入口、听写、中译英、挖空。不替代课文听读、课外原句、金句闯关和纸笔听写。

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:keyu_app/api.dart';
import 'package:keyu_app/screens/short_sentence.dart';
import 'package:keyu_app/screens/unit.dart';
import 'package:keyu_app/short_sentence_rules.dart';
import 'package:keyu_app/speech.dart';
import 'package:keyu_app/voice.dart';
import 'package:keyu_app/widgets.dart';
import 'package:material_ui/material_ui.dart';

const _plain = 'Please listen to the short sentence, then write it down.';
const _translation = '请先听这句短句，再把它写下来。';

final _posts = <Map<String, dynamic>>[];

Map<String, dynamic> _setBody() => {
      'notice': '这些短句是原创示例，不是教材原文。这不是词表里的纸笔听写，也不是金句闯关。',
      'unlockNote': '入口暂定与课文听读相同。是否改口径还待确认。这里按单元出题。',
      'sentences': [
        {
          'key': 'l1',
          'seq': 1,
          'text': 'Please [[listen]] to the short sentence, then write it down.',
          'plain': _plain,
          'translation': _translation,
          'note': '原创示例，非教材原文。',
        },
      ],
    };

Map<String, dynamic> _check(Map<String, dynamic> body) {
  final mode = body['mode'] as String;
  var correct = false;
  if (mode == 'cloze') {
    final blanks = (body['blanks'] as List?)?.cast<String>() ?? const [];
    correct = blanks.length == 1 && blanks.single.trim().toLowerCase() == 'listen';
  } else {
    correct = (body['text'] as String?)?.trim().toLowerCase() == _plain.toLowerCase();
  }
  return {
    'correct': correct,
    'expected': _plain,
    'expectedBlanks': ['listen'],
    'mode': mode,
  };
}

http.Client _backend() => MockClient((req) async {
      final path = '${req.method} ${req.url.path}';
      if (path == 'GET /api/units/1/groups') {
        return http.Response(jsonEncode({
          'unit': {'id': 1, 'seq': 1, 'title': 'Unit 1'},
          'groups': [
            {'index': 0, 'size': 2, 'completed': false, 'unlocked': true, 'preview': ['habit'], 'matchCompleted': false},
          ],
        }), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      if (path == 'GET /api/units/1/short-sentences') {
        return http.Response(jsonEncode(_setBody()), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      if (path == 'POST /api/units/1/short-sentences/l1') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        _posts.add(body);
        return http.Response(jsonEncode(_check(body)), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return http.Response(jsonEncode({'error': 'not found $path'}), 404);
    });

Widget _app(Widget home) => AppScope(
      api: Api(client: _backend(), baseUrl: 'http://x'),
      speech: Speech(),
      voice: MemoryVoice(),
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

  test('三种练法的名称和提示', () {
    expect(shortSentenceModeTitle(ShortSentenceMode.dictation), '听写');
    expect(shortSentenceModeTitle(ShortSentenceMode.translate), '中译英');
    expect(shortSentenceModeTitle(ShortSentenceMode.cloze), '挖空');
    expect(parseShortSentence('Please [[listen]] now.').plain, 'Please listen now.');
  });

  testWidgets('还没学完一组也能从单元页进入短句练习', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(const UnitScreen(unitId: 1, title: 'Unit 1')));
    await tester.pumpAndSettle();
    expect(find.text('课本短句练习'), findsOneWidget);
    expect(find.text('金句闯关'), findsNothing);
    await _tap(tester, '课本短句练习');
    expect(find.text('选一种练法'), findsOneWidget);
    expect(find.text('听写'), findsOneWidget);
    expect(find.text('中译英'), findsOneWidget);
    expect(find.text('挖空'), findsOneWidget);
    expect(find.textContaining('不是教材原文'), findsWidgets);
    expect(find.textContaining('还待确认'), findsOneWidget);
  });

  testWidgets('听写：先藏英文，大小写不同也算对', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(const ShortSentenceScreen(unitId: 1, title: 'Unit 1')));
    await tester.pumpAndSettle();
    await _tap(tester, '听写');
    expect(find.text(_plain), findsNothing);
    expect(find.text('再听一遍'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  PLEASE LISTEN TO THE SHORT SENTENCE, THEN WRITE IT DOWN. ');
    await _tap(tester, '核对');
    expect(find.textContaining('写对了'), findsOneWidget);
    expect(_posts.single['mode'], 'dictation');
    await _tap(tester, '完成');
    expect(find.textContaining('听写练完了'), findsOneWidget);
    expect(find.textContaining('不计入打卡'), findsOneWidget);
  });

  testWidgets('中译英：只看中文，写出英文', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(const ShortSentenceScreen(unitId: 1, title: 'Unit 1')));
    await tester.pumpAndSettle();
    await _tap(tester, '中译英');
    expect(find.text(_translation), findsOneWidget);
    expect(find.text(_plain), findsNothing);
    await tester.enterText(find.byType(TextField), _plain);
    await _tap(tester, '核对');
    expect(find.textContaining('写对了'), findsOneWidget);
    expect(_posts.single['mode'], 'translate');
  });

  testWidgets('挖空：补上被挖掉的部分，小错可以再试', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(const ShortSentenceScreen(unitId: 1, title: 'Unit 1')));
    await tester.pumpAndSettle();
    await _tap(tester, '挖空');
    expect(find.textContaining('Please'), findsOneWidget);
    expect(find.text(_plain), findsNothing);
    await tester.enterText(find.byType(TextField), 'listens');
    await _tap(tester, '核对');
    expect(find.textContaining('还没对上'), findsOneWidget);
    expect(find.text(_plain), findsNothing);
    await _tap(tester, '再试一次');
    await tester.enterText(find.byType(TextField), 'Listen');
    await _tap(tester, '核对');
    expect(find.textContaining('写对了'), findsOneWidget);
    expect(_posts.map((p) => p['mode']), ['cloze', 'cloze']);
    expect(_posts.last['blanks'], ['Listen']);
  });
}
