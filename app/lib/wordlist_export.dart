// 词表打印 / 导出 PDF。
//
// 范围是暂定的：只含学生在词表页当前筛选下已经能看到的已解锁词，
// 字段只有单词、音标和中文释义。未解锁的词、例句和课文都不进入导出。
// 教材版权和最终导出范围还没定，这里不是产品决定。

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';

class WordListExportException implements Exception {
  WordListExportException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 给学生看的一句说明。屏幕、打印页和 PDF 用同一句，避免把暂定范围写成定论。
const wordListExportNote =
    '范围暂定：只含当前词表页已经展示的词（已解锁；选了某一组就只有该组）。字段只有单词、音标和中文释义。遮盖只影响屏幕，不改变这份导出。未解锁的词、例句和课文都不包含。教材版权和最终导出范围还没定，这不是最终方案。';

class WordListSheetRow {
  const WordListSheetRow({required this.headword, this.phonetic, required this.meaning});
  final String headword;
  final String? phonetic;
  final String meaning;
}

class WordListSheet {
  const WordListSheet({required this.unitTitle, required this.scopeLabel, required this.rows});

  final String unitTitle;
  final String scopeLabel;
  final List<WordListSheetRow> rows;

  /// [groupIndex] 与词表页的分组筛选一致：null 表示「全部」里已解锁的词。
  factory WordListSheet.fromLexicon({
    required String unitTitle,
    required int? groupIndex,
    required List<LexiconWord> words,
  }) {
    final picked = words.where((item) {
      if (!item.unlocked) return false;
      return groupIndex == null || item.groupIndex == groupIndex;
    });
    return WordListSheet(
      unitTitle: unitTitle.trim(),
      scopeLabel: groupIndex == null ? '已解锁的全部词' : '第 ${groupIndex + 1} 组',
      rows: [
        for (final item in picked)
          if (item.word.headword.trim().isNotEmpty)
            WordListSheetRow(
              headword: item.word.headword.trim(),
              phonetic: _phonetic(item.word.phonetic),
              meaning: item.word.meaning.trim(),
            ),
      ],
    );
  }
}

String? _phonetic(String? value) {
  final text = value?.trim();
  if (text == null || text.isEmpty) return null;
  return text;
}

String wordListPdfFilename(WordListSheet sheet) {
  final raw = '${sheet.unitTitle}-${sheet.scopeLabel}';
  final safe = raw.replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001F]+'), '-').replaceAll(RegExp(r'\s+'), ' ').trim();
  return '课屿-${safe.isEmpty ? '词表' : safe}.pdf';
}

/// 内置 Noto Sans（英文、音标）和 Noto Sans SC（GB2312 汉字）。与屏幕是同一套字体。
class WordListFonts {
  WordListFonts({
    required this.regular,
    required this.bold,
    required this.sc,
    required this.regularBytes,
    required this.boldBytes,
    required this.scBytes,
  });

  final pw.Font regular;
  final pw.Font bold;
  final pw.Font sc;
  final Uint8List regularBytes;
  final Uint8List boldBytes;
  final Uint8List scBytes;

  static Future<WordListFonts>? _loading;

  static Future<WordListFonts> load() => _loading ??= _load();

  static Future<WordListFonts> _load() async {
    final regularData = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final scData = await rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf');
    Uint8List copy(ByteData data) => Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    return WordListFonts(
      regular: pw.Font.ttf(regularData),
      bold: pw.Font.ttf(boldData),
      sc: pw.Font.ttf(scData),
      regularBytes: copy(regularData),
      boldBytes: copy(boldData),
      scBytes: copy(scData),
    );
  }
}

abstract class WordListOutput {
  const WordListOutput();

  /// 打开打印。返回一句给界面提示的话；没有额外提示时返回 null。
  Future<String?> printSheet(WordListSheet sheet, WordListFonts fonts);

  /// 导出 PDF 文件。返回一句给界面提示的话。
  Future<String?> downloadPdf(WordListSheet sheet, WordListFonts fonts);
}

pw.TextStyle _pdfStyle(WordListFonts fonts, {required double size, PdfColor? color, bool bold = false}) => pw.TextStyle(
      font: bold ? fonts.bold : fonts.regular,
      fontNormal: fonts.regular,
      fontBold: fonts.bold,
      fontFallback: [fonts.sc],
      fontSize: size,
      color: color,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );

Future<Uint8List> buildWordListPdf(WordListSheet sheet, WordListFonts fonts, {bool compress = true}) async {
  try {
    final brand = PdfColor.fromHex('#0E8F82');
    final ink = PdfColor.fromHex('#132A2E');
    final muted = PdfColor.fromHex('#7D9498');
    final line = PdfColor.fromHex('#DCE7E4');
    final band = PdfColor.fromHex('#E6F5F3');
    final doc = pw.Document(
      title: '课屿 ${sheet.unitTitle} 词表',
      author: '课屿',
      creator: '课屿',
      compress: compress,
    );
    final theme = pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold, fontFallback: [fonts.sc]);
    doc.addPage(pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 42),
        theme: theme,
      ),
      maxPages: 80,
      header: (context) {
        if (context.pageNumber == 1) return pw.SizedBox();
        return pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Text('课屿 · ${sheet.unitTitle} · ${sheet.scopeLabel}', style: _pdfStyle(fonts, size: 9, color: muted)),
        );
      },
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('课屿 · 范围暂定，待确认', style: _pdfStyle(fonts, size: 8, color: muted)),
          pw.Text('${context.pageNumber} / ${context.pagesCount}', style: _pdfStyle(fonts, size: 8, color: muted)),
        ],
      ),
      build: (context) => [
        pw.Text('课屿', style: _pdfStyle(fonts, size: 11, color: brand, bold: true)),
        pw.SizedBox(height: 4),
        pw.Text(sheet.unitTitle.isEmpty ? '词表' : sheet.unitTitle, style: _pdfStyle(fonts, size: 18, color: ink, bold: true)),
        pw.SizedBox(height: 2),
        pw.Text('词表 · ${sheet.scopeLabel} · ${sheet.rows.length} 个词', style: _pdfStyle(fonts, size: 11, color: ink)),
        pw.SizedBox(height: 6),
        pw.Text(wordListExportNote, style: _pdfStyle(fonts, size: 9, color: muted)),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          headers: const ['序号', '单词', '音标', '释义'],
          data: [
            for (var i = 0; i < sheet.rows.length; i++)
              ['${i + 1}', sheet.rows[i].headword, sheet.rows[i].phonetic ?? '', sheet.rows[i].meaning],
          ],
          headerStyle: _pdfStyle(fonts, size: 10, color: PdfColors.white, bold: true),
          headerDecoration: pw.BoxDecoration(color: brand),
          cellStyle: _pdfStyle(fonts, size: 11, color: ink),
          oddCellStyle: _pdfStyle(fonts, size: 11, color: ink),
          oddRowDecoration: pw.BoxDecoration(color: band),
          headerAlignment: pw.Alignment.center,
          cellAlignment: pw.Alignment.centerLeft,
          cellAlignments: const {0: pw.Alignment.center},
          columnWidths: {
            0: const pw.FixedColumnWidth(48),
            1: const pw.FlexColumnWidth(2.2),
            2: const pw.FlexColumnWidth(2.2),
            3: const pw.FlexColumnWidth(3.2),
          },
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          border: pw.TableBorder(
            left: pw.BorderSide(color: line),
            right: pw.BorderSide(color: line),
            top: pw.BorderSide(color: line),
            bottom: pw.BorderSide(color: line),
            horizontalInside: pw.BorderSide(color: line),
            verticalInside: pw.BorderSide(color: line),
          ),
        ),
      ],
    ));
    return await doc.save();
  } catch (e) {
    final text = e.toString();
    if (text.contains('Unable to find a font')) {
      throw WordListExportException('有的字不在内置中文字体里，这份 PDF 写不出来。可以改用打印，浏览器会用系统字体补上。');
    }
    throw WordListExportException('PDF 没有生成：$text');
  }
}

String buildWordListPrintHtml(WordListSheet sheet, WordListFonts fonts) {
  final rows = StringBuffer();
  for (var i = 0; i < sheet.rows.length; i++) {
    final row = sheet.rows[i];
    rows.write(
      '<tr><td class="n">${i + 1}</td><td>${_esc(row.headword)}</td>'
      '<td class="ipa">${_esc(row.phonetic ?? '')}</td><td>${_esc(row.meaning)}</td></tr>',
    );
  }
  final title = _esc(sheet.unitTitle.isEmpty ? '词表' : sheet.unitTitle);
  return '''
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<title>${_esc('课屿 ${sheet.unitTitle} 词表')}</title>
<style>
@font-face { font-family: KeyuSans; src: url(data:font/ttf;base64,${base64Encode(fonts.regularBytes)}) format("truetype"); font-weight: 400; font-style: normal; }
@font-face { font-family: KeyuSans; src: url(data:font/ttf;base64,${base64Encode(fonts.boldBytes)}) format("truetype"); font-weight: 700; font-style: normal; }
@font-face { font-family: KeyuSC; src: url(data:font/ttf;base64,${base64Encode(fonts.scBytes)}) format("truetype"); font-weight: 400; font-style: normal; }
@page { size: A4; margin: 16mm; }
* { box-sizing: border-box; }
body {
  margin: 0;
  color: #132A2E;
  font-family: KeyuSans, KeyuSC, "PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", "Noto Sans CJK SC", "Noto Sans SC", sans-serif;
}
.toolbar {
  display: flex;
  gap: 12px;
  align-items: center;
  margin-bottom: 16px;
  padding: 10px 12px;
  background: #E6F5F3;
  border: 1px solid #BBE3DE;
  border-radius: 12px;
}
.toolbar button {
  font: inherit;
  font-weight: 700;
  color: #fff;
  background: #0E8F82;
  border: 0;
  border-radius: 10px;
  padding: 8px 16px;
  cursor: pointer;
}
.toolbar span { color: #4F696D; font-size: 13px; }
.brand { color: #0E8F82; font-weight: 700; margin: 0 0 6px; }
h1 { font-size: 22px; margin: 0 0 4px; }
.meta { margin: 0 0 8px; }
.note { color: #7D9498; font-size: 12px; line-height: 1.5; margin: 0 0 16px; }
table { width: 100%; border-collapse: collapse; }
th { background: #0E8F82; color: #fff; font-weight: 700; text-align: center; }
th, td { border: 1px solid #DCE7E4; padding: 8px 10px; text-align: left; vertical-align: top; }
tr:nth-child(even) td { background: #E6F5F3; }
th:first-child, td.n { width: 4.5em; white-space: nowrap; text-align: center; }
td.n { color: #4F696D; }
.ipa { color: #4F696D; }
@media print { .toolbar { display: none !important; } }
</style>
</head>
<body>
<div class="toolbar">
  <button type="button" onclick="window.print()">打印</button>
  <span>若没有自动弹出打印对话框，点这里。对话框里也可以选择存储为 PDF。</span>
</div>
<p class="brand">课屿</p>
<h1>$title</h1>
<p class="meta">词表 · ${_esc(sheet.scopeLabel)} · ${sheet.rows.length} 个词</p>
<p class="note">${_esc(wordListExportNote)}</p>
<table>
<thead><tr><th>序号</th><th>单词</th><th>音标</th><th>释义</th></tr></thead>
<tbody>$rows</tbody>
</table>
<script>
window.addEventListener('load', function () {
  var ready = document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve();
  ready.then(function () { window.print(); });
});
</script>
</body>
</html>
''';
}

String _esc(String value) => const HtmlEscape(HtmlEscapeMode.element).convert(value);
