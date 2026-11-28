// 课文高亮：只点亮教研标出的词形，变形里的原形不会被点亮。

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:keyu_app/api.dart';
import 'package:keyu_app/screens/highlight.dart';
import 'package:keyu_app/speech.dart';
import 'package:keyu_app/voice.dart';
import 'package:keyu_app/widgets.dart';
import 'package:material_ui/material_ui.dart';

const _highlight = {
  'index': 0,
  'notice': '只高亮内容里标出的实际词形，不按单词原形自动扫描。学完本组即可查看。',
  'passages': [
    {
      'key': 'sample-u1-demo',
      'title': '示例短文：怎么记住一个词',
      'note': '原创示例，非教材原文。',
      'lines': [
        {
          'seq': 5,
          'en': 'She discovered a patient way to improve her memory.',
          'cn': '她发现了一种耐心提高记忆的方法。',
          'marks': [
            {'start': 4, 'end': 14, 'form': 'discovered', 'wordId': 3, 'headword': 'discover', 'meaning': '发现'},
          ],
        },
        {
          'seq': 6,
          'en': 'Daily practices can increase what you keep.',
          'cn': '每天的那些练习，可以让你记住更多。',
          'marks': [],
        },
      ],
    },
  ],
};

http.Client _backend() => MockClient((req) async {
      if (req.method == 'GET' && req.url.path == '/api/units/1/groups/0/highlights') {
        return http.Response(jsonEncode(_highlight), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return http.Response(jsonEncode({'error': 'not found'}), 404);
    });

void main() {
  testWidgets('点高亮词看到释义，未标注的 practices 不会变成高亮', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AppScope(
      api: Api(client: _backend(), baseUrl: 'http://x'),
      speech: Speech(),
      voice: MemoryVoice(),
      child: const MaterialApp(home: HighlightScreen(unitId: 1, index: 0, title: 'Unit 1')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('discovered'), findsOneWidget);
    expect(find.text('Daily practices can increase what you keep.'), findsOneWidget);
    expect(find.text('发现'), findsNothing);

    await tester.tap(find.text('discovered'));
    await tester.pumpAndSettle();
    expect(find.text('discovered（discover）'), findsOneWidget);
    expect(find.text('发现'), findsOneWidget);
    expect(find.text('听这句'), findsWidgets);
  });
}
