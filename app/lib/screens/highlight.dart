// 课文高亮：只按教研标出的实际词形显示本组词。不按原形自动扫描。
// 学完本组即可进入。消消乐是否必须先完成，解锁判定仍待确认。

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../speech.dart';
import '../theme.dart';
import '../widgets.dart';

class HighlightScreen extends StatefulWidget {
  const HighlightScreen({super.key, required this.unitId, required this.index, required this.title});
  final int unitId;
  final int index;
  final String title;

  @override
  State<HighlightScreen> createState() => _HighlightScreenState();
}

class _HighlightScreenState extends State<HighlightScreen> {
  Future<HighlightSet>? _future;
  Speech? _speech;
  PassageMark? _picked;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _speech = AppScope.of(context).speech;
    _future ??= AppScope.of(context).api.highlights(widget.unitId, widget.index);
  }

  @override
  void dispose() {
    _speech?.stop();
    super.dispose();
  }

  void _reload() {
    final next = AppScope.of(context).api.highlights(widget.unitId, widget.index);
    setState(() {
      _future = next;
      _picked = null;
    });
  }

  void _pick(PassageMark mark) {
    setState(() => _picked = mark);
    _speech?.speak(mark.headword);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.title} · 第 ${widget.index + 1} 组课文高亮')),
      body: FutureBuilder<HighlightSet>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorRetry(error: snap.error!, onRetry: _reload);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          return _body(snap.data!);
        },
      ),
    );
  }

  Widget _body(HighlightSet set) {
    final text = Theme.of(context).textTheme;
    if (set.passages.isEmpty) {
      return PageBody(
        child: SurfaceCard(
          padding: const EdgeInsets.all(24),
          child: Text('${set.notice}\n\n这一组在课文里还没有标注。'),
        ),
      );
    }
    return PageBody(
      child: ListView(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.highlight_rounded, size: 17, color: AppColors.brandDark),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(set.notice, style: text.bodySmall?.copyWith(color: AppColors.inkSecondary))),
          ]),
        ),
        if (_picked != null) ...[
          const SizedBox(height: 14),
          SurfaceCard(
            color: AppColors.brandSoft,
            borderColor: AppColors.brand,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    _picked!.form == _picked!.headword ? _picked!.headword : '${_picked!.form}（${_picked!.headword}）',
                    style: text.titleLarge?.copyWith(color: AppColors.brandDark),
                  ),
                  const SizedBox(height: 2),
                  Text(_picked!.meaning, style: text.bodyLarge?.copyWith(color: AppColors.ink)),
                ]),
              ),
              IconButton(
                onPressed: () => _speech?.speak(_picked!.headword),
                icon: const Icon(Icons.volume_up_rounded, color: AppColors.brandDark),
                tooltip: '发音',
              ),
            ]),
          ),
        ],
        for (final p in set.passages) ...[
          const SizedBox(height: 20),
          Text(p.title, style: text.headlineSmall),
          if (p.note != null) ...[
            const SizedBox(height: 4),
            Text(p.note!, style: text.bodySmall?.copyWith(color: AppColors.inkSecondary)),
          ],
          const SizedBox(height: 10),
          for (final line in p.lines) ...[
            _Line(
              line: line,
              pickedWordId: _picked?.wordId,
              onMark: _pick,
              onSpeak: () => _speech?.speak(line.en),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ]),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.line, required this.pickedWordId, required this.onMark, required this.onSpeak});
  final HighlightLine line;
  final int? pickedWordId;
  final void Function(PassageMark) onMark;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final marks = [...line.marks]..sort((a, b) => a.start.compareTo(b.start));
    final spans = <InlineSpan>[];
    var i = 0;
    for (final m in marks) {
      if (m.start > i) spans.add(TextSpan(text: line.en.substring(i, m.start)));
      final active = pickedWordId == m.wordId;
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: Material(
          color: active ? AppColors.brand : AppColors.amberSoft,
          borderRadius: BorderRadius.circular(7),
          child: InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: () => onMark(m),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              child: Text(
                m.form,
                style: TextStyle(
                  fontSize: 20,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : AppColors.amberInk,
                ),
              ),
            ),
          ),
        ),
      ));
      i = m.end;
    }
    if (i < line.en.length) spans.add(TextSpan(text: line.en.substring(i)));
    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(style: const TextStyle(fontSize: 20, height: 1.55, color: AppColors.ink), children: spans)),
        const SizedBox(height: 8),
        Text(line.cn, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onSpeak,
            icon: const Icon(Icons.volume_up_rounded, size: 18),
            label: const Text('听这句'),
          ),
        ),
      ]),
    );
  }
}
