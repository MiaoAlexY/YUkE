// 词表打印 / 导出：范围暂定为当前词表页已展示的已解锁词，中文要进到 PDF 和打印页。

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:keyu_app/api.dart';
import 'package:keyu_app/models.dart';
import 'package:keyu_app/screens/wordlist.dart';
import 'package:keyu_app/screens/wordlist_export_screen.dart';
import 'package:keyu_app/speech.dart';
import 'package:keyu_app/theme.dart';
import 'package:keyu_app/voice.dart';
import 'package:keyu_app/widgets.dart';
import 'package:keyu_app/wordlist_export.dart';
import 'package:material_ui/material_ui.dart';

Word _word(int id, String head, String meaning, {String? phonetic, String? exampleEn, String? exampleCn, String? pos}) => Word(
      id: id,
      headword: head,
      meaning: meaning,
      phonetic: phonetic,
      pos: pos,
      exampleEn: exampleEn,
      exampleCn: exampleCn,
      syllables: const ['x'],
      choices: [meaning],
    );

LexiconWord _item(int id, String head, String meaning,
        {required int group, required bool unlocked, String? phonetic, String? exampleEn, String? exampleCn, String? pos}) =>
    LexiconWord(
      groupIndex: group,
      unlocked: unlocked,
      learned: false,
      learnedToday: false,
      due: false,
      word: _word(id, head, meaning, phonetic: phonetic, exampleEn: exampleEn, exampleCn: exampleCn, pos: pos),
    );

void expectPdfHasText(List<int> pdf, String text) {
  final ascii = String.fromCharCodes(pdf);
  for (final rune in text.runes) {
    final hex = rune.toRadixString(16).toUpperCase().padLeft(4, '0');
    // 未压缩时，ToUnicode 用 <4E60> 这种写法把字形映回汉字。
    final inCmap = ascii.contains('<$hex>') || ascii.contains('<${hex.toLowerCase()}>');
    final rawUtf16 = _containsBytes(pdf, [(rune >> 8) & 0xFF, rune & 0xFF]);
    expect(inCmap || rawUtf16, isTrue, reason: 'PDF 里找不到 U+$hex（${String.fromCharCode(rune)}）');
  }
}

bool _containsBytes(List<int> data, List<int> needle) {
  if (needle.isEmpty || data.length < needle.length) return false;
  for (var i = 0; i <= data.length - needle.length; i++) {
    var ok = true;
    for (var j = 0; j < needle.length; j++) {
      if (data[i + j] != needle[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return true;
  }
  return false;
}

class _FakeOutput extends WordListOutput {
  WordListSheet? printed;
  WordListSheet? downloaded;

  @override
  Future<String?> printSheet(WordListSheet sheet, WordListFonts fonts) async {
    printed = sheet;
    return '已打开打印页';
  }

  @override
  Future<String?> downloadPdf(WordListSheet sheet, WordListFonts fonts) async {
    downloaded = sheet;
    return '已开始下载 PDF';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WordListFonts fonts;

  setUpAll(() async {
    fonts = await WordListFonts.load();
  });

  test('只导出当前筛选下已解锁词的单词、音标和释义', () {
    final words = [
      _item(1, 'habit', '习惯', group: 0, unlocked: true, phonetic: ' /ˈhæbɪt/ ', exampleEn: 'DO_NOT_EXPORT_EXAMPLE', exampleCn: '不要导出的例句', pos: 'n.'),
      _item(2, 'apple', '苹果', group: 0, unlocked: true, phonetic: ''),
      _item(3, 'river', '河流', group: 1, unlocked: true, phonetic: '/ˈrɪvər/'),
      _item(4, 'secret', '机密', group: 2, unlocked: false, phonetic: '/ˈsiːkrət/'),
    ];

    final all = WordListSheet.fromLexicon(unitTitle: ' 示例单元 ', groupIndex: null, words: words);
    expect(all.unitTitle, '示例单元');
    expect(all.scopeLabel, '已解锁的全部词');
    expect(all.rows.map((row) => row.headword).toList(), ['habit', 'apple', 'river']);
    expect(all.rows.map((row) => row.meaning).toList(), ['习惯', '苹果', '河流']);
    expect(all.rows.first.phonetic, '/ˈhæbɪt/');
    expect(all.rows[1].phonetic, isNull);
    expect(all.rows.map((row) => '${row.headword}|${row.phonetic}|${row.meaning}').join('\n'), isNot(contains('机密')));
    expect(all.rows.map((row) => '${row.headword}|${row.phonetic}|${row.meaning}').join('\n'), isNot(contains('secret')));
    expect(all.rows.map((row) => '${row.headword}|${row.phonetic}|${row.meaning}').join('\n'), isNot(contains('DO_NOT_EXPORT_EXAMPLE')));
    expect(all.rows.map((row) => '${row.headword}|${row.phonetic}|${row.meaning}').join('\n'), isNot(contains('不要导出的例句')));
    expect(all.rows.map((row) => '${row.headword}|${row.phonetic}|${row.meaning}').join('\n'), isNot(contains('n.')));

    final group = WordListSheet.fromLexicon(unitTitle: '示例单元', groupIndex: 1, words: words);
    expect(group.scopeLabel, '第 2 组');
    expect(group.rows.map((row) => row.headword).toList(), ['river']);
    expect(group.rows.single.meaning, '河流');

    final lockedOnly = WordListSheet.fromLexicon(unitTitle: '示例单元', groupIndex: 2, words: words);
    expect(lockedOnly.rows, isEmpty);
    expect(wordListPdfFilename(group), '课屿-示例单元-第 2 组.pdf');
    expect(wordListPdfFilename(WordListSheet(unitTitle: 'A/B:C', scopeLabel: '已解锁的全部词', rows: const [])), '课屿-A-B-C-已解锁的全部词.pdf');
  });

  test('打印页保留中文和音标，并转义标记', () {
    final sheet = WordListSheet(
      unitTitle: '示例<单元>',
      scopeLabel: '已解锁的全部词',
      rows: const [
        WordListSheetRow(headword: 'habit', phonetic: '/ˈhæbɪt/', meaning: '习惯'),
        WordListSheetRow(headword: 'a<b>', phonetic: null, meaning: '义&法'),
      ],
    );
    final html = buildWordListPrintHtml(sheet, fonts);
    expect(html, contains('lang="zh-CN"'));
    expect(html, contains('charset="utf-8"'));
    expect(html, contains('@font-face'));
    expect(html, contains('data:font/ttf;base64,'));
    expect(html, contains('习惯'));
    expect(html, contains('/ˈhæbɪt/'));
    expect(html, contains('示例&lt;单元&gt;'));
    expect(html, contains('a&lt;b&gt;'));
    expect(html, contains('义&amp;法'));
    expect(html, isNot(contains('a<b>')));
    expect(html, contains(wordListExportNote));
    expect(html, contains('window.print()'));
    expect(html, isNot(contains('DO_NOT_EXPORT_EXAMPLE')));
  });

  test('PDF 嵌入字体后中文和音标可按 Unicode 找到', () async {
    final words = [
      _item(1, 'habit', '习惯', group: 0, unlocked: true, phonetic: '/ˈhæbɪt/', exampleEn: 'DO_NOT_EXPORT_EXAMPLE', exampleCn: '不要导出的例句'),
      _item(2, 'secret', '机密', group: 1, unlocked: false),
    ];
    final sheet = WordListSheet.fromLexicon(unitTitle: '示例单元', groupIndex: null, words: words);
    final pdf = await buildWordListPdf(sheet, fonts, compress: false);
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(pdf.length, greaterThan(1000));
    expectPdfHasText(pdf, '习惯');
    expectPdfHasText(pdf, '课屿');
    expectPdfHasText(pdf, '示例单元');
    expectPdfHasText(pdf, '音标');
    expectPdfHasText(pdf, '释义');
    expectPdfHasText(pdf, '/ˈhæbɪt/');
    final ascii = String.fromCharCodes(pdf);
    expect(ascii, isNot(contains('DO_NOT_EXPORT_EXAMPLE')));
    // 「要」只出现在被排除的例句「不要导出的例句」里，范围说明和表头都没有这个字。
    final yao = '要'.runes.single.toRadixString(16).toUpperCase();
    expect(ascii.contains('<$yao>'), isFalse);
  });

  test('多行词表可以分页写完', () async {
    final sheet = WordListSheet(
      unitTitle: '长列表',
      scopeLabel: '已解锁的全部词',
      rows: [
        for (var i = 0; i < 80; i++) WordListSheetRow(headword: 'word$i', phonetic: '/w$i/', meaning: '词$i'),
      ],
    );
    final pdf = await buildWordListPdf(sheet, fonts, compress: false);
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expectPdfHasText(pdf, '词0');
    expectPdfHasText(pdf, '词79');
  });

  testWidgets('词表入口按当前筛选打开预览，遮盖不改变导出', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final lexicon = {
      'unit': {'id': 1, 'seq': 1, 'title': '示例单元'},
      'words': [
        {
          'id': 1, 'headword': 'habit', 'phonetic': '/ˈhæbɪt/', 'pos': 'n.', 'meaning': '习惯',
          'syllables': ['hab'], 'exampleEn': 'DO_NOT_EXPORT_EXAMPLE', 'exampleCn': '不要导出的例句', 'image': null,
          'choices': ['习惯'], 'groupIndex': 0, 'unlocked': true, 'learned': true, 'learnedToday': true, 'due': false,
        },
        {
          'id': 2, 'headword': 'river', 'phonetic': '/ˈrɪvər/', 'pos': 'n.', 'meaning': '河流',
          'syllables': ['riv'], 'exampleEn': null, 'exampleCn': null, 'image': null,
          'choices': ['河流'], 'groupIndex': 1, 'unlocked': true, 'learned': false, 'learnedToday': false, 'due': false,
        },
        {'id': 3, 'headword': 'secret', 'groupIndex': 2, 'unlocked': false, 'learned': false, 'learnedToday': false, 'due': false},
      ],
    };
    final client = MockClient((req) async {
      if (req.url.path == '/api/units/1/words') {
        return http.Response(jsonEncode(lexicon), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return http.Response(jsonEncode({'error': 'not found'}), 404);
    });
    await tester.pumpWidget(AppScope(
      api: Api(client: client, baseUrl: 'http://x'),
      speech: Speech(),
      voice: MemoryVoice(),
      child: MaterialApp(theme: AppTheme.light(), home: const WordListScreen(unitId: 1)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('habit'), findsOneWidget);
    expect(find.text('secret'), findsNothing);
    expect(find.text('打印 / 导出 PDF'), findsOneWidget);

    await tester.tap(find.text('遮中文'));
    await tester.pumpAndSettle();
    expect(find.text('习惯'), findsNothing);

    await tester.tap(find.text('打印 / 导出 PDF'));
    await tester.pumpAndSettle();
    expect(find.text('打印词表'), findsOneWidget);
    expect(find.text('习惯'), findsOneWidget);
    expect(find.text('河流'), findsOneWidget);
    expect(find.text('secret'), findsNothing);
    expect(find.text('机密'), findsNothing);
    expect(find.textContaining('DO_NOT_EXPORT_EXAMPLE'), findsNothing);
    expect(find.textContaining('范围暂定'), findsOneWidget);
    expect(find.text('下载 PDF'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('第 2 组'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('打印 / 导出 PDF'));
    await tester.pumpAndSettle();
    expect(find.text('河流'), findsOneWidget);
    expect(find.text('习惯'), findsNothing);
    expect(find.textContaining('第 2 组'), findsWidgets);
  });

  testWidgets('打印和下载把当前词表交给导出', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final output = _FakeOutput();
    final sheet = WordListSheet.fromLexicon(
      unitTitle: '示例单元',
      groupIndex: 0,
      words: [_item(1, 'habit', '习惯', group: 0, unlocked: true, phonetic: '/ˈhæbɪt/')],
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: WordListExportScreen(sheet: sheet, output: output, loadFonts: () async => fonts),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('打印'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(output.printed?.rows.single.meaning, '习惯');
    expect(find.text('已打开打印页'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold))).hideCurrentSnackBar();
    await tester.pumpAndSettle();

    await tester.tap(find.text('下载 PDF'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(output.downloaded?.rows.single.headword, 'habit');
    expect(output.downloaded?.scopeLabel, '第 1 组');
    expect(find.text('已开始下载 PDF'), findsOneWidget);
  });
}
