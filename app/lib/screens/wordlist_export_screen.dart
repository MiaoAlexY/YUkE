// 词表打印预览。范围和字段见 wordlist_export.dart，这里不另作决定。

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets.dart';
import '../wordlist_export.dart';
import '../wordlist_output.dart';

class WordListExportScreen extends StatefulWidget {
  const WordListExportScreen({super.key, required this.sheet, this.output, this.loadFonts});

  final WordListSheet sheet;
  final WordListOutput? output;
  final Future<WordListFonts> Function()? loadFonts;

  @override
  State<WordListExportScreen> createState() => _WordListExportScreenState();
}

class _WordListExportScreenState extends State<WordListExportScreen> {
  WordListFonts? _fonts;
  Object? _fontError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final fonts = await (widget.loadFonts?.call() ?? WordListFonts.load());
      if (mounted) setState(() => _fonts = fonts);
    } catch (error) {
      if (mounted) setState(() => _fontError = error);
    }
  }

  Future<void> _run(Future<String?> Function(WordListOutput output, WordListFonts fonts) action) async {
    final fonts = _fonts;
    if (fonts == null || _busy) return;
    setState(() => _busy = true);
    final output = widget.output ?? createWordListOutput();
    try {
      final message = await action(output, fonts);
      if (!mounted) return;
      if (message != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sheet = widget.sheet;
    final ready = _fonts != null && _fontError == null;
    return Scaffold(
      appBar: AppBar(title: const Text('打印词表')),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.canvas,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Wrap(spacing: 12, runSpacing: 12, children: [
                    OutlinedButton.icon(
                      onPressed: ready && !_busy ? () => _run((output, fonts) => output.printSheet(sheet, fonts)) : null,
                      icon: const Icon(Icons.print_rounded),
                      label: const Text('打印'),
                    ),
                    FilledButton.icon(
                      onPressed: ready && !_busy ? () => _run((output, fonts) => output.downloadPdf(sheet, fonts)) : null,
                      icon: const Icon(Icons.picture_as_pdf_rounded),
                      label: const Text('下载 PDF'),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
      body: PageBody(
        child: ListView(children: [
          SurfaceCard(
            color: AppColors.amberSoft,
            borderColor: const Color(0xFFF3E0B0),
            shadow: false,
            padding: const EdgeInsets.all(16),
            child: Text(wordListExportNote, style: text.bodyMedium?.copyWith(color: AppColors.amberInk, height: 1.5)),
          ),
          const SizedBox(height: 16),
          Text(sheet.unitTitle.isEmpty ? '词表' : sheet.unitTitle, style: text.headlineSmall),
          const SizedBox(height: 4),
          Text('词表 · ${sheet.scopeLabel} · ${sheet.rows.length} 个词', style: text.titleMedium),
          if (_fontError != null) ...[
            const SizedBox(height: 8),
            Text('字体没有准备好，暂时不能打印或下载。', style: text.bodyMedium?.copyWith(color: AppColors.danger)),
          ] else if (!ready) ...[
            const SizedBox(height: 8),
            Text('正在准备打印字体…', style: text.bodySmall),
          ],
          const SizedBox(height: 12),
          if (sheet.rows.isEmpty)
            const SurfaceCard(
              padding: EdgeInsets.symmetric(vertical: 28, horizontal: 20),
              child: Center(child: Text('没有可导出的词')),
            )
          else
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(children: [
                for (var i = 0; i < sheet.rows.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: AppColors.border),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                        width: 36,
                        child: Text('${i + 1}', style: text.bodyMedium?.copyWith(color: AppColors.inkMuted)),
                      ),
                      Expanded(
                        flex: 2,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(sheet.rows[i].headword, style: text.titleMedium),
                          if (sheet.rows[i].phonetic != null)
                            Text(sheet.rows[i].phonetic!, style: text.bodySmall?.copyWith(color: AppColors.inkSecondary)),
                        ]),
                      ),
                      const SizedBox(width: 12),
                      Expanded(flex: 3, child: Text(sheet.rows[i].meaning, style: text.bodyLarge)),
                    ]),
                  ),
                ],
              ]),
            ),
        ]),
      ),
    );
  }
}
