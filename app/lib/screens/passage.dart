// 课文听读：中英对照、遮盖、自动播放、逐句跟读回放。
// 未获教材授权，界面只展示内容文件里的句子，并标明须为原创示例。

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../speech.dart';
import '../theme.dart';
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
      return const PageBody(
        child: SurfaceCard(
          padding: EdgeInsets.all(24),
          child: Text('这一单元还没有课文。教材原文须等出版社授权，当前只展示内容文件里的原创示例。'),
        ),
      );
    }
    final p = set.passages[_passage.clamp(0, set.passages.length - 1)];
    final line = p.lines[_line.clamp(0, p.lines.length - 1)];
    final hideEn = _cover == _Cover.en && !_peek;
    final hideZh = _cover == _Cover.zh && !_peek;
    final text = Theme.of(context).textTheme;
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
              child: Icon(Icons.info_outline_rounded, size: 17, color: AppColors.inkSecondary),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(set.notice, style: text.bodySmall?.copyWith(color: AppColors.inkSecondary))),
          ]),
        ),
        if (set.passages.length > 1) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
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
        const SizedBox(height: 16),
        Text(p.title, style: text.headlineSmall),
        if (p.note != null) ...[
          const SizedBox(height: 4),
          Text(p.note!, style: text.bodySmall?.copyWith(color: AppColors.inkSecondary)),
        ],
        const SizedBox(height: 14),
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
        const SizedBox(height: 16),
        Row(children: [
          StatusPill(label: '第 ${_line + 1}/${p.lines.length} 句'),
          const SizedBox(width: 12),
          Expanded(child: RoundedProgressBar(value: (_line + 1) / p.lines.length, height: 7)),
        ]),
        const SizedBox(height: 12),
        SurfaceCard(
          padding: const EdgeInsets.all(22),
          onTap: _cover == _Cover.none ? null : () => setState(() => _peek = !_peek),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            hideEn
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text('英文已遮盖，点击显示', style: TextStyle(fontSize: 16, color: AppColors.inkMuted, fontWeight: FontWeight.w600)),
                  )
                : Text(line.en, style: const TextStyle(fontSize: 21, height: 1.5, fontWeight: FontWeight.w600, color: AppColors.ink)),
            const SizedBox(height: 12),
            hideZh
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text('中文已遮盖，点击显示', style: TextStyle(fontSize: 14.5, color: AppColors.inkMuted, fontWeight: FontWeight.w600)),
                  )
                : Text(line.cn, style: text.bodyLarge?.copyWith(color: AppColors.inkSecondary)),
          ]),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, children: [
          OutlinedButton.icon(
            onPressed: () => AppScope.of(context).speech.speak(line.en),
            icon: const Icon(Icons.volume_up_rounded, size: 19),
            label: const Text('听这句'),
          ),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              backgroundColor: _auto ? AppColors.dangerSoft : AppColors.brandSoft,
              foregroundColor: _auto ? AppColors.danger : AppColors.brandDark,
            ),
            onPressed: _auto ? _stopAuto : () => _autoplay(p.lines),
            icon: Icon(_auto ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 20),
            label: Text(_auto ? '停止播放' : '自动播放'),
          ),
          if (_line > 0)
            OutlinedButton.icon(
              onPressed: () {
                _stopAuto();
                setState(() { _line--; _peek = false; _done = false; });
              },
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('上一句'),
            ),
        ]),
        const SizedBox(height: 18),
        if (_done)
          SurfaceCard(
            color: AppColors.successSoft,
            borderColor: AppColors.successBorder,
            shadow: false,
            padding: const EdgeInsets.all(20),
            child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.check_circle_rounded, color: AppColors.success),
              SizedBox(width: 8),
              Text('这一篇的句子都跟过了。', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.success, fontSize: 16)),
            ]),
          )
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
