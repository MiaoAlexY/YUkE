import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'wordlist_export.dart';

WordListOutput createWordListOutput() => const WebWordListOutput();

class WebWordListOutput extends WordListOutput {
  const WebWordListOutput();

  @override
  Future<String?> printSheet(WordListSheet sheet, WordListFonts fonts) async {
    // 必须在点击这一轮里打开窗口，否则浏览器会拦截弹窗。
    final win = web.window.open('', '_blank');
    if (win == null) {
      throw WordListExportException('浏览器拦截了打印窗口，请允许弹窗后再打印。');
    }
    final page = buildWordListPrintHtml(sheet, fonts);
    win.document.open();
    win.document.write(page.toJS);
    win.document.close();
    return '已打开打印页。若没有弹出打印对话框，在新页面里点「打印」。';
  }

  @override
  Future<String?> downloadPdf(WordListSheet sheet, WordListFonts fonts) async {
    final bytes = await buildWordListPdf(sheet, fonts);
    final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: 'application/pdf'));
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = wordListPdfFilename(sheet);
    final body = web.document.body;
    if (body == null) {
      web.URL.revokeObjectURL(url);
      throw WordListExportException('浏览器没有页面，无法下载。');
    }
    body.appendChild(anchor);
    anchor.click();
    anchor.remove();
    unawaited(Future<void>.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url)));
    return '已开始下载 PDF。';
  }
}
