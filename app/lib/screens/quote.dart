// 金句闯关：跟读 → 填空背诵 → 无提示背诵。
// 语音评测厂商还没选定。分数是本机音量暂代，录音不上传。
// 60–85 分可以再试或先过（暂定）。降级完成是否算通过、是否解锁模块四，也还没定。

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../follow_score.dart';
import '../models.dart';
import '../quote_rules.dart';
import '../speech.dart';
import '../theme.dart';
import '../voice.dart';
import '../widgets.dart';

class QuoteScreen extends StatefulWidget {
  const QuoteScreen({super.key, required this.unitId, required this.title});
  final int unitId;
  final String title;

  @override
  State<QuoteScreen> createState() => _QuoteScreenState();
}

class _QuoteScreenState extends State<QuoteScreen> {
  Future<QuoteSet>? _future;
  Voice? _voice;
  Speech? _speech;
  final _confetti = GlobalKey<ConfettiState>();
  final _recite = TextEditingController();
  final _blanks = <TextEditingController>[];
  var _applied = false;
  var _sentence = 0;
  var _stage = QuoteStage.shadow;
  var _finished = false;
  var _degraded = false;
  var _micBlocked = false;
  var _recording = false;
  var _starting = false;
  var _busy = false;
  var _playing = false;
  String? _clip;
  List<LevelSample> _samples = [];
  Timer? _wave;
  QuoteDecision? _decision;
  int _gen = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _voice = AppScope.of(context).voice;
    _speech = AppScope.of(context).speech;
    _future ??= AppScope.of(context).api.quotes(widget.unitId);
  }

  @override
  void dispose() {
    _gen++;
    _wave?.cancel();
    if (_recording || _starting) _voice?.stop();
    _speech?.stop();
    for (final c in _blanks) {
      c.dispose();
    }
    _recite.dispose();
    super.dispose();
  }

  void _reload() {
    final next = AppScope.of(context).api.quotes(widget.unitId);
    setState(() {
      _future = next;
      _applied = false;
      _decision = null;
    });
  }

  void _apply(QuoteSet set) {
    if (_applied) return;
    _applied = true;
    final resume = resumeQuotes(set.quotes.map((q) => q.key).toList(), quoteDone(set.progress));
    _finished = resume.finished || set.quotes.isEmpty;
    if (!_finished) {
      _sentence = resume.sentence;
      _stage = resume.stage;
      if (_stage == QuoteStage.shadow) _speak(set.quotes[_sentence].plain);
    }
  }

  void _speak(String text) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _speech?.speak(text);
    });
  }

  List<TextEditingController> _fields(int n) {
    while (_blanks.length < n) {
      _blanks.add(TextEditingController());
    }
    return _blanks;
  }

  Future<void> _stopRecording() async {
    _wave?.cancel();
    _wave = null;
    if (_recording || _starting) {
      try {
        await _voice?.stop();
      } catch (_) {}
    }
    _recording = false;
    _starting = false;
  }

  Future<void> _toggle() async {
    if (_busy || _starting) return;
    final voice = _voice;
    if (voice == null) return;
    if (_recording) {
      final gen = _gen;
      _wave?.cancel();
      _wave = null;
      final clip = await voice.stop();
      if (!mounted || gen != _gen) return;
      final samples = List<LevelSample>.of(voice.samples);
      final score = clip == null ? null : AppScope.of(context).scorer.score(_currentPlain(), samples);
      setState(() {
        _recording = false;
        _samples = samples;
        _clip = clip ?? _clip;
        if (clip == null) {
          _micBlocked = true;
          _degraded = true;
        }
      });
      if (clip != null) await _submit(localScore: score?.overall);
      return;
    }
    final gen = ++_gen;
    _starting = true;
    if (mounted) setState(() {});
    try {
      await voice.start();
      if (!mounted || gen != _gen) {
        await voice.stop();
        return;
      }
      setState(() {
        _recording = true;
        _starting = false;
        _decision = null;
        _samples = List<LevelSample>.of(voice.samples);
      });
      _wave = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (!mounted || !_recording) return;
        setState(() => _samples = List<LevelSample>.of(voice.samples));
      });
    } catch (_) {
      _starting = false;
      if (mounted && gen == _gen) {
        setState(() {
          _recording = false;
          _micBlocked = true;
          _degraded = true;
        });
      }
    }
  }

  Future<void> _playMine() async {
    final clip = _clip;
    if (clip == null) return;
    setState(() => _playing = true);
    try {
      await AppScope.of(context).voice.play(clip);
    } catch (_) {}
    if (mounted) setState(() => _playing = false);
  }

  String _currentPlain() {
    final set = _set;
    if (set == null || _sentence >= set.quotes.length) return '';
    return set.quotes[_sentence].plain;
  }

  QuoteSet? _set;

  Future<void> _submit({int? localScore, List<String>? blanks, String? text, String? midChoice}) async {
    final set = _set;
    if (set == null || _busy || _sentence >= set.quotes.length) return;
    _busy = true;
    if (mounted) setState(() {});
    final body = <String, Object?>{
      'stage': _stage.name,
      'degraded': _degraded,
    };
    if (localScore != null) body['localScore'] = localScore;
    if (blanks != null) body['blanks'] = blanks;
    if (text != null) body['text'] = text;
    if (midChoice != null) body['midChoice'] = midChoice;
    try {
      final decision = await AppScope.of(context).api.submitQuote(widget.unitId, set.quotes[_sentence].key, body);
      if (!mounted) return;
      setState(() {
        _decision = decision;
        _busy = false;
      });
      if (decision.outcome == 'provisional_high') {
        WidgetsBinding.instance.addPostFrameCallback((_) => _confetti.currentState?.burst());
      }
      if (decision.outcome == 'retry' && decision.message == '再试一次') {
        try {
          await HapticFeedback.lightImpact();
        } catch (_) {}
      }
    } catch (e) {
      _busy = false;
      if (mounted) {
        setState(() {});
        showError(context, e);
      }
    }
  }

  Future<void> _checkText(ParsedQuote parsed) async {
    if (_stage == QuoteStage.recite) {
      await _submit(text: _recite.text);
      return;
    }
    final fields = _fields(parsed.forms.length);
    await _submit(blanks: [for (var i = 0; i < parsed.forms.length; i++) fields[i].text]);
  }

  Future<void> _goNext(QuoteSet set) async {
    _gen++;
    await _stopRecording();
    if (!mounted) return;
    setState(() {
      _decision = null;
      _clip = null;
      _samples = [];
      _recite.clear();
      for (final c in _blanks) {
        c.clear();
      }
      if (!_micBlocked) _degraded = false;
      final at = quoteStageOrder.indexOf(_stage);
      if (at + 1 < quoteStageOrder.length) {
        _stage = quoteStageOrder[at + 1];
      } else if (_sentence + 1 < set.quotes.length) {
        _sentence++;
        _stage = QuoteStage.shadow;
        _speak(set.quotes[_sentence].plain);
      } else {
        _finished = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.title} · 金句闯关')),
      body: FutureBuilder<QuoteSet>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorRetry(error: snap.error!, onRetry: _reload);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          _set = snap.data;
          _apply(snap.data!);
          return Confetti(key: _confetti, child: _body(snap.data!));
        },
      ),
    );
  }

  Widget _body(QuoteSet set) {
    if (set.quotes.isEmpty) {
      return const PageBody(
        child: SurfaceCard(
          padding: EdgeInsets.all(24),
          child: Text('这一单元还没有金句。未获教材授权前，只使用内容文件里的原创示例，不放教材原文。'),
        ),
      );
    }
    if (_finished) return PageBody(child: _summary(set));
    final quote = set.quotes[_sentence];
    final parsed = parseQuoteText(quote.text);
    return PageBody(
      child: ListView(children: [
        _note(set.notice),
        const SizedBox(height: 8),
        Text(set.unlockNote, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkSecondary)),
        const SizedBox(height: 14),
        Row(children: [
          const StatusPill(label: '非正式评测'),
          const SizedBox(width: 8),
          StatusPill(
            label: '第 ${_sentence + 1}/${set.quotes.length} 句',
            background: AppColors.surfaceMuted,
            foreground: AppColors.inkSecondary,
          ),
        ]),
        const SizedBox(height: 12),
        Text(quoteStageTitle(_stage), style: Theme.of(context).textTheme.headlineSmall),
        if (quote.note != null) ...[
          const SizedBox(height: 4),
          Text(quote.note!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkSecondary)),
        ],
        const SizedBox(height: 12),
        _prompt(quote, parsed),
        const SizedBox(height: 12),
        if (_degraded) _banner(
          _micBlocked ? '麦克风不可用，已改为文本填空。不会挡住学习。' : '环境嘈杂，已改为文本填空。不会挡住学习。',
          AppColors.amberSoft,
          AppColors.amberInk,
          Icons.mic_off_rounded,
        ),
        if (_recording || _samples.isNotEmpty) ...[
          const SizedBox(height: 12),
          VolumeWave(samples: _samples),
        ],
        if (_decision != null) ...[
          const SizedBox(height: 12),
          _result(_decision!),
        ],
        const SizedBox(height: 14),
        _actions(quote, parsed),
      ]),
    );
  }

  Widget _note(String text) {
    return Container(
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
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkSecondary))),
      ]),
    );
  }

  Widget _prompt(QuoteItem quote, ParsedQuote parsed) {
    final showPlain = _stage == QuoteStage.shadow && !_degraded;
    final showEnglishAnswer = _stage == QuoteStage.recite && _decision?.advance == true;
    return SurfaceCard(
      padding: const EdgeInsets.all(22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (showPlain)
          Text(quote.plain, style: const TextStyle(fontSize: 21, height: 1.5, fontWeight: FontWeight.w600, color: AppColors.ink))
        else if (_stage == QuoteStage.recite)
          Text(
            '看着中文，说出英文原句。',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.inkSecondary),
          )
        else
          _cloze(parsed),
        if (showEnglishAnswer) ...[
          const SizedBox(height: 12),
          Text(quote.plain, style: const TextStyle(fontSize: 18, height: 1.45, fontWeight: FontWeight.w600, color: AppColors.brandDark)),
        ],
        const SizedBox(height: 12),
        Text(
          quote.translation,
          style: TextStyle(
            fontSize: _stage == QuoteStage.recite ? 22 : 16,
            height: 1.45,
            fontWeight: _stage == QuoteStage.recite ? FontWeight.w700 : FontWeight.w500,
            color: _stage == QuoteStage.recite ? AppColors.ink : AppColors.inkSecondary,
          ),
        ),
      ]),
    );
  }

  Widget _cloze(ParsedQuote parsed) {
    final fields = _fields(parsed.forms.length);
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, runSpacing: 8, children: [
      for (final piece in parsed.pieces)
        if (piece.index == null)
          Text(piece.text!, style: const TextStyle(fontSize: 20, height: 1.5, fontWeight: FontWeight.w600, color: AppColors.ink))
        else
          SizedBox(
            width: 120,
            child: TextField(
              controller: fields[piece.index!],
              textAlign: TextAlign.center,
              decoration: const InputDecoration(hintText: '____', isDense: true),
            ),
          ),
    ]);
  }

  Widget _result(QuoteDecision decision) {
    final high = decision.outcome == 'provisional_high' || decision.outcome == 'text_ok';
    final bad = decision.outcome == 'retry' || decision.outcome == 'text_wrong';
    final color = high ? AppColors.success : bad ? AppColors.danger : AppColors.amberInk;
    final bg = high ? AppColors.successSoft : bad ? AppColors.dangerSoft : AppColors.amberSoft;
    return SurfaceCard(
      color: bg,
      borderColor: high ? AppColors.successBorder : bad ? AppColors.dangerBorder : AppColors.amber,
      shadow: false,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (decision.outcome == 'provisional_high')
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Icon(Icons.celebration_rounded, color: AppColors.amber),
          ),
        Text(decision.message, style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 16, height: 1.4)),
        if (decision.localScore != null) ...[
          const SizedBox(height: 6),
          Text('暂代分 ${decision.localScore} · local-energy', style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        ],
        if (!decision.official) ...[
          const SizedBox(height: 4),
          Text('不是正式语音评测分。', style: Theme.of(context).textTheme.bodySmall),
        ],
      ]),
    );
  }

  Widget _actions(QuoteItem quote, ParsedQuote parsed) {
    final textMode = _degraded || _stage != QuoteStage.shadow;
    final nextLabel = _stage != QuoteStage.recite
        ? '下一关'
        : _sentence + 1 < (_set?.quotes.length ?? 0)
            ? '下一句'
            : '完成';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_stage == QuoteStage.shadow)
        OutlinedButton.icon(
          onPressed: () => AppScope.of(context).speech.speak(quote.plain),
          icon: const Icon(Icons.volume_up_rounded, size: 19),
          label: const Text('听标准原音'),
        ),
      if (!_degraded) ...[
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            backgroundColor: _recording ? AppColors.danger : AppColors.brandSoft,
            foregroundColor: _recording ? Colors.white : AppColors.brandDark,
            minimumSize: const Size.fromHeight(52),
          ),
          onPressed: (_starting || _busy) ? null : _toggle,
          icon: Icon(_recording ? Icons.stop_rounded : Icons.mic_rounded, size: 22),
          label: Text(_recording ? '停止录音' : '开始录音'),
        ),
      ],
      if (_clip != null && !_degraded) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _playing ? null : _playMine,
          icon: Icon(_playing ? Icons.graphic_eq_rounded : Icons.play_circle_outline_rounded),
          label: const Text('听我的发音'),
        ),
      ],
      if (textMode) ...[
        if (_stage == QuoteStage.recite) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _recite,
            decoration: const InputDecoration(hintText: '输入英文原句', border: OutlineInputBorder()),
          ),
        ],
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _busy ? null : () => _checkText(parsed),
          child: const Text('核对'),
        ),
      ],
      if (_decision?.outcome == 'choose') ...[
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _busy ? null : () => setState(() => _decision = null),
              child: const Text('再试一次'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              onPressed: _busy || _decision?.localScore == null
                  ? null
                  : () => _submit(localScore: _decision!.localScore, midChoice: 'skip'),
              child: const Text('先过（暂定）'),
            ),
          ),
        ]),
      ],
      if (_decision?.advance == true) ...[
        const SizedBox(height: 10),
        FilledButton(onPressed: _busy ? null : () => _goNext(_set!), child: Text(nextLabel)),
      ],
      const SizedBox(height: 8),
      if (!_degraded)
        TextButton(
          onPressed: _recording ? null : () => setState(() => _degraded = true),
          child: const Text('环境太吵，改用文本填空'),
        )
      else if (!_micBlocked)
        TextButton(
          onPressed: () => setState(() => _degraded = false),
          child: const Text('改回朗读'),
        ),
    ]);
  }

  Widget _summary(QuoteSet set) {
    return ListView(children: [
      _note(set.notice),
      const SizedBox(height: 14),
      SurfaceCard(
        color: AppColors.successSoft,
        borderColor: AppColors.successBorder,
        shadow: false,
        padding: const EdgeInsets.all(20),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.celebration_rounded, color: AppColors.amber),
            SizedBox(width: 8),
            Text('这组金句的三关都走完了', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: AppColors.success)),
          ]),
          SizedBox(height: 10),
          Text('高于 85 分的「通关成功」是本机音量暂代分，不是正式语音评测，这次不发学币。'),
          SizedBox(height: 6),
          Text('60–85 分如果选了「先过」，只是暂定。是否算通关、是否发学币，还没定。'),
          SizedBox(height: 6),
          Text('麦克风不可用或环境嘈杂时的文本填空记为「降级完成」（暂定）。是否计为通过、是否解锁模块四，还没定，这里不解锁。'),
        ]),
      ),
    ]);
  }

  Widget _banner(String text, Color bg, Color fg, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: fg, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: fg, fontSize: 13.5, height: 1.45))),
      ]),
    );
  }
}

/// 录音过程中的音量条。只画本机采样，不上传。
class VolumeWave extends StatelessWidget {
  const VolumeWave({super.key, required this.samples});
  final List<LevelSample> samples;

  @override
  Widget build(BuildContext context) {
    final bars = samples.length <= 28 ? samples : samples.sublist(samples.length - 28);
    final shown = bars.isEmpty ? const [LevelSample(0, -60)] : bars;
    return Container(
      key: const ValueKey('volume-wave'),
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final sample in shown)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: FractionallySizedBox(
                heightFactor: _level(sample.db),
                alignment: Alignment.bottomCenter,
                child: const DecoratedBox(
                  decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.all(Radius.circular(2))),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  double _level(double db) {
    final t = ((db + 60) / 60).clamp(0.0, 1.0);
    return 0.08 + 0.92 * t;
  }
}
