// 课文听读：中英对照、遮盖、自动播放、逐句跟读回放。
// 未获教材授权，界面只展示内容文件里的句子，并标明须为原创示例。

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../speech.dart';
import '../widgets.dart';
import 'follow.dart';

enum _Cover { none, zh, en }

class PassageScreen extends StatefulWidget {
  const PassageScreen({super.key, required this.unitId, required this.title});
  final int unitId;
  final String title;

  @override
  State<PassageScreen> createState() => _PassageScreenState();
}

class _PassageScreenState extends State<PassageScreen> {
  Future<PassageSet>? _future;
  Speech? _speech;
  int _passage = 0;
  int _line = 0;
  _Cover _cover = _Cover.none;
  bool _peek = false;
  int _playGen = 0;
  bool _auto = false;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _speech = AppScope.of(context).speech;
    _future ??= AppScope.of(context).api.passages(widget.unitId);
  }

  @override
  void dispose() {
    _playGen++;
    _speech?.stop();
    super.dispose();
  }

  void _reload() {
    final next = AppScope.of(context).api.passages(widget.unitId);
    setState(() {
      _future = next;
    });
  }

  Future<void> _autoplay(List<PassageLine> lines) async {
    final gen = ++_playGen;
    setState(() => _auto = true);
    final speech = AppScope.of(context).speech;
    for (var i = _line; i < lines.length; i++) {
      if (!mounted || gen != _playGen) return;
      setState(() { _line = i; _peek = false; });
      await speech.speakAndWait(lines[i].en);
    }
    if (mounted && gen == _playGen) setState(() => _auto = false);
  }

  void _stopAuto() {
    _playGen++;
    _speech?.stop();
    if (mounted) setState(() => _auto = false);
  }

  Future<void> _finishLine(Passage passage, PassageLine line, int total) async {
    try {
      await AppScope.of(context).api.markFollow(widget.unitId, passage.key, line.seq);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (!mounted) return;
    if (_line + 1 < total) {
      setState(() { _line++; _peek = false; _done = false; });
    } else {
      setState(() => _done = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.title} · 课文')),
      body: FutureBuilder<PassageSet>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorRetry(error: snap.error!, onRetry: _reload);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          return _body(snap.data!);
        },
      ),
    );
  }

  Widget _body(PassageSet set) {
    if (set.passages.isEmpty) {
      return const PageBody(child: Text('这一单元还没有课文。教材原文须等出版社授权，当前只展示内容文件里的原创示例。'));
    }
    final p = set.passages[_passage.clamp(0, set.passages.length - 1)];
    final line = p.lines[_line.clamp(0, p.lines.length - 1)];
    final hideEn = _cover == _Cover.en && !_peek;
    final hideZh = _cover == _Cover.zh && !_peek;
    final text = Theme.of(context).textTheme;
    return PageBody(
      child: ListView(children: [
        Text(set.notice, style: text.bodyMedium),
        if (set.passages.length > 1) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (var i = 0; i < set.passages.length; i++)
              ChoiceChip(
                label: Text(set.passages[i].title),
                selected: _passage == i,
                onSelected: (_) {
                  _stopAuto();
                  setState(() { _passage = i; _line = 0; _peek = false; _done = false; });
                },
              ),
          ]),
        ],
        if (p.note != null) ...[const SizedBox(height: 8), Text(p.note!, style: text.titleSmall)],
        const SizedBox(height: 12),
        Text(p.title, style: text.titleLarge),
        const SizedBox(height: 12),
        SegmentedButton<_Cover>(
          segments: const [
            ButtonSegment(value: _Cover.none, label: Text('中英对照')),
            ButtonSegment(value: _Cover.zh, label: Text('遮中文')),
            ButtonSegment(value: _Cover.en, label: Text('遮英文')),
          ],
          selected: {_cover},
          onSelectionChanged: (s) {
            if (s.isEmpty) return;
            setState(() { _cover = s.first; _peek = false; });
          },
        ),
        const SizedBox(height: 12),
        Text('第 ${_line + 1}/${p.lines.length} 句', style: text.labelLarge),
        const SizedBox(height: 8),
        Card(
          child: InkWell(
            onTap: _cover == _Cover.none ? null : () => setState(() => _peek = !_peek),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(hideEn ? '英文已遮盖，点击显示' : line.en, style: const TextStyle(fontSize: 20, height: 1.4)),
                const SizedBox(height: 8),
                Text(hideZh ? '中文已遮盖，点击显示' : line.cn),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton(onPressed: () => AppScope.of(context).speech.speak(line.en), child: const Text('听这句')),
          FilledButton.tonal(
            onPressed: _auto ? _stopAuto : () => _autoplay(p.lines),
            child: Text(_auto ? '停止播放' : '自动播放'),
          ),
          if (_line > 0)
            OutlinedButton(onPressed: () {
              _stopAuto();
              setState(() { _line--; _peek = false; _done = false; });
            }, child: const Text('上一句')),
        ]),
        const SizedBox(height: 16),
        if (_done)
          const Text('这一篇的句子都跟过了。', textAlign: TextAlign.center)
        else
          FollowBox(
            key: ValueKey('${p.key}-${line.seq}'),
            speakText: line.en,
            title: '跟读这一句',
            autoSpeak: false,
            continueLabel: _line + 1 < p.lines.length ? '读完这句' : '读完这篇',
            onContinue: () => _finishLine(p, line, p.lines.length),
          ),
      ]),
    );
  }
}
