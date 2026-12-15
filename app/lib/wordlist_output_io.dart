import 'dart:io';

import 'wordlist_export.dart';

WordListOutput createWordListOutput() => IoWordListOutput();

class IoWordListOutput extends WordListOutput {
  @override
  Future<String?> printSheet(WordListSheet sheet, WordListFonts fonts) => _save(sheet, fonts, open: true);

  @override
  Future<String?> downloadPdf(WordListSheet sheet, WordListFonts fonts) => _save(sheet, fonts, open: true);

  Future<String?> _save(WordListSheet sheet, WordListFonts fonts, {required bool open}) async {
    final bytes = await buildWordListPdf(sheet, fonts);
    final file = File('${Directory.systemTemp.path}/${wordListPdfFilename(sheet)}');
    await file.writeAsBytes(bytes, flush: true);
    if (open && await _open(file.path)) return '已打开 PDF。';
    return 'PDF 已保存到 ${file.path}';
  }

  Future<bool> _open(String path) async {
    try {
      if (Platform.isMacOS) return (await Process.run('open', [path])).exitCode == 0;
      if (Platform.isWindows) return (await Process.run('cmd', ['/c', 'start', '', path])).exitCode == 0;
      if (Platform.isLinux) return (await Process.run('xdg-open', [path])).exitCode == 0;
    } catch (_) {
      return false;
    }
    return false;
  }
}
