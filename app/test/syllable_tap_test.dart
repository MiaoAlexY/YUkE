// 学词页点音节：有切片地址就播放，没有就交给系统朗读。

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:keyu_app/api.dart';
import 'package:keyu_app/models.dart';
import 'package:keyu_app/screens/exercises.dart';
import 'package:keyu_app/speech.dart';
import 'package:keyu_app/voice.dart';
import 'package:keyu_app/widgets.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('点有切片的音节会播放该地址，没有切片的音节不播放文件', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final voice = MemoryVoice();
    final word = Word(
      id: 1,
      headword: 'curious',
      meaning: '好奇的',
      syllables: const ['cu', 'ri', 'ous'],
      syllableAudio: const ['', 'https://example.com/ri.mp3', ''],
      choices: const ['好奇的'],
    );
    await tester.pumpWidget(AppScope(
      api: Api(client: MockClient((_) async => http.Response('{}', 404)), baseUrl: 'http://x'),
      speech: Speech(),
      voice: voice,
      child: MaterialApp(home: Scaffold(body: LearnStep(word: word, onDone: () {}))),
    ));
    await tester.pump();

    await tester.tap(find.text('cu'));
    await tester.pump();
    expect(voice.lastPlayed, isNull);

    await tester.tap(find.text('ri'));
    await tester.pump();
    expect(voice.lastPlayed, 'https://example.com/ri.mp3');
  });
}
