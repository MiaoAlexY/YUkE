// 课文高亮：只按教研标出的实际词形显示本组词。不按原形自动扫描。
// 学完本组即可进入。消消乐是否必须先完成，解锁判定仍待确认。

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../speech.dart';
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
      return PageBody(child: Text('${set.notice}\n\n这一组在课文里还没有标注。'));
    }
    return PageBody(
      child: ListView(children: [
        Text(set.notice, style: text.bodyMedium),
        if (_picked != null) ...[
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              title: Text(_picked!.form == _picked!.headword ? _picked!.headword : '${_picked!.form}（${_picked!.headword}）'),
              subtitle: Text(_picked!.meaning),
            ),
          ),
        ],
        for (final p in set.passages) ...[
          const SizedBox(height: 16),
          Text(p.title, style: text.titleLarge),
          if (p.note != null) Text(p.note!, style: text.titleSmall),
          for (final line in p.lines) ...[
            const SizedBox(height: 8),
            _Line(line: line, onMark: _pick, onSpeak: () => _speech?.speak(line.en)),
          ],
        ],
      ]),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.line, required this.onMark, required this.onSpeak});
  final HighlightLine line;
  final void Function(PassageMark) onMark;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final marks = [...line.marks]..sort((a, b) => a.start.compareTo(b.start));
    final spans = <InlineSpan>[];
    var i = 0;
    for (final m in marks) {
      if (m.start > i) spans.add(TextSpan(text: line.en.substring(i, m.start)));
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: InkWell(
          onTap: () => onMark(m),
          child: Text(m.form, style: TextStyle(fontSize: 20, height: 1.4, fontWeight: FontWeight.bold, backgroundColor: scheme.secondaryContainer, color: scheme.onSecondaryContainer)),
        ),
      ));
      i = m.end;
    }
    if (i < line.en.length) spans.add(TextSpan(text: line.en.substring(i)));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(TextSpan(style: const TextStyle(fontSize: 20, height: 1.4), children: spans)),
          const SizedBox(height: 8),
          Text(line.cn),
          Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: onSpeak, child: const Text('听这句'))),
        ]),
      ),
    );
  }
}
