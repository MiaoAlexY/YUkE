import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'exercises.dart';
import 'follow.dart';
import 'highlight.dart';
import 'match.dart';

/// 一组单词的学习流程：
/// 逐词（学 → 读 → 选 → 拆 → 拼 → 写）→ 课外原句（AI 讲解 → 填空）→ 真题 → 打卡
class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key, required this.unitId, required this.index});
  final int unitId;
  final int index;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

enum _Kind { learn, read, choose, split, spell, write, sentence, question }

class _Step {
  const _Step(this.kind, {this.word, this.sentence, this.question});
  final _Kind kind;
  final Word? word;
  final Sentence? sentence;
  final Question? question;

  String get label => switch (kind) {
        _Kind.learn => '学',
        _Kind.read => '读',
        _Kind.choose => '选',
        _Kind.split => '拆',
        _Kind.spell => '拼',
        _Kind.write => '写',
        _Kind.sentence => '课外原句',
        _Kind.question => '真题',
      };
}

class _StudyScreenState extends State<StudyScreen> {
  Future<GroupContent>? _future;
  List<_Step> _steps = const [];
  int _pos = 0;
  int _correct = 0;
  int _answered = 0;
  CompleteResult? _done;
  bool _finishing = false;
  final _confetti = GlobalKey<ConfettiState>();

  /// 当前这一步已用时长（试用埋点）
  final _stepWatch = Stopwatch()..start();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<GroupContent> _load() async {
    final g = await AppScope.of(context).api.group(widget.unitId, widget.index);
    _steps = [
      for (final w in g.words) ...[
        _Step(_Kind.learn, word: w),
        _Step(_Kind.read, word: w),
        _Step(_Kind.choose, word: w),
        if (w.syllables.length > 1) _Step(_Kind.split, word: w), // 单音节词跳过「拆」
        _Step(_Kind.spell, word: w),
        _Step(_Kind.write, word: w),
      ],
      for (final s in g.sentences) _Step(_Kind.sentence, sentence: s),
      for (final q in g.questions) _Step(_Kind.question, question: q),
    ];
    // 接着上次的进度；内容变动导致总步数不一致时从头开始
    final r = g.resume;
    if (r != null && r.stepCount == _steps.length && r.step > 0 && r.step < _steps.length) {
      _pos = r.step;
      _correct = r.correct;
      _answered = r.answered;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('已接着上次的进度继续（${(r.step * 100 / r.stepCount).round()}%）'),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(label: '从头开始', textColor: const Color(0xFFFFD166), onPressed: _restart),
        ));
      });
    }
    _stepWatch.reset();
    return g;
  }

  Future<void> _restart() async {
    try {
      await AppScope.of(context).api.clearProgress(widget.unitId, widget.index);
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    if (mounted) {
      setState(() {
        _pos = 0;
        _correct = 0;
        _answered = 0;
        _stepWatch.reset();
      });
    }
  }

  void _next([bool? correct]) {
    final api = AppScope.of(context).api;
    final s = _steps[_pos];
    api.logEvent(
      unitId: widget.unitId,
      groupIndex: widget.index,
      step: _pos,
      kind: s.kind.name,
      wordId: s.word?.id ?? s.sentence?.wordId ?? s.question?.wordId,
      correct: correct,
      durationMs: _stepWatch.elapsedMilliseconds,
    );
    _stepWatch.reset();
    if (correct != null) {
      _answered++;
      if (correct) {
        _correct++;
        _confetti.currentState?.burst();
      }
    }
    if (_pos + 1 < _steps.length) {
      setState(() => _pos++);
      // 每走完一步保存一次，中途退出下次接着学
      AppScope.of(context).api.saveProgress(widget.unitId, widget.index,
          step: _pos, stepCount: _steps.length, correct: _correct, answered: _answered);
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    setState(() => _finishing = true);
    try {
      final r = await AppScope.of(context).api.completeGroup(widget.unitId, widget.index);
      if (!mounted) return;
      setState(() => _done = r);
      _confetti.currentState?.burst();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('第 ${widget.index + 1} 组')),
      body: FutureBuilder<GroupContent>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetry(error: snap.error!, onRetry: () {
              final next = _load();
              setState(() {
                _future = next;
              });
            });
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final g = snap.data!;
          if (_steps.isEmpty) return const Center(child: Text('本组没有内容'));
          return Confetti(
            key: _confetti,
            child: _done != null ? _summary(g) : _studying(g),
          );
        },
      ),
    );
  }

  Widget _stepWidget(_Step s) {
    final key = ValueKey(_pos);
    return switch (s.kind) {
      _Kind.learn => LearnStep(key: key, word: s.word!, onDone: _next),
      _Kind.read => ReadStep(key: key, word: s.word!.headword, onDone: () => _next()),
      _Kind.choose => ChooseStep(key: key, word: s.word!, onDone: _next),
      _Kind.split => TileStep(key: key, word: s.word!, mode: TileMode.syllables, onDone: _next),
      _Kind.spell => TileStep(key: key, word: s.word!, mode: TileMode.letters, onDone: _next),
      _Kind.write => WriteStep(key: key, word: s.word!, onDone: _next),
      _Kind.sentence => SentenceStep(key: key, sentence: s.sentence!, onDone: _next),
      _Kind.question => QuestionStep(key: key, question: s.question!, onDone: _next),
    };
  }

  Widget _studying(GroupContent g) {
    final s = _steps[_pos];
    final wordIndex = s.word == null ? null : g.words.indexOf(s.word!) + 1;
    final phase = s.word != null ? '学词 $wordIndex/${g.words.length} · ${s.label}' : s.label;
    final wordKinds = s.word == null
        ? const <_Kind>[]
        : [
            _Kind.learn,
            _Kind.read,
            _Kind.choose,
            if (s.word!.syllables.length > 1) _Kind.split,
            _Kind.spell,
            _Kind.write,
          ];
    final currentWordKindIndex = wordKinds.indexOf(s.kind);

    return Column(children: [
      Container(
        color: AppColors.canvas,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(children: [
              Row(children: [
                Expanded(child: RoundedProgressBar(value: (_pos + 1) / _steps.length, height: 8)),
                const SizedBox(width: 12),
                Text(
                  '${_pos + 1}/${_steps.length}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.inkSecondary),
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                StatusPill(label: phase),
                const Spacer(),
                if (wordKinds.isNotEmpty)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < wordKinds.length; i++)
                      Container(
                        margin: const EdgeInsets.only(left: 4),
                        width: i == currentWordKindIndex ? 22 : 16,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i < currentWordKindIndex
                              ? AppColors.success
                              : i == currentWordKindIndex
                                  ? AppColors.brand
                                  : AppColors.border,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                  ]),
              ]),
            ]),
          ),
        ),
      ),
      Expanded(
        child: _finishing
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(child: PageBody(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), child: _stepWidget(s))),
      ),
    ]);
  }

  Widget _summary(GroupContent g) {
    final d = _done!;
    final text = Theme.of(context).textTheme;
    return CelebrationHero(
      icon: Icons.emoji_events_rounded,
      iconColor: AppColors.amber,
      haloColor: AppColors.amberSoft,
      title: '今日打卡成功！',
      subtitleWidgets: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.canvas,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Text(
            '学会 ${g.words.length} 个词 · 答对 $_correct/$_answered · 连续打卡 ${d.streak} 天',
            style: text.titleMedium,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 10),
        Text('这些词明天会进入复习，记得回来哦。', style: text.bodyMedium, textAlign: TextAlign.center),
      ],
      actions: [
        FilledButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => MatchScreen(unitId: widget.unitId, index: widget.index),
          )),
          icon: const Icon(Icons.grid_view_rounded),
          label: const Text('玩本组消消乐'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => HighlightScreen(unitId: widget.unitId, index: widget.index, title: '本组'),
          )),
          icon: const Icon(Icons.highlight_rounded, color: AppColors.brand),
          label: const Text('看本组词在课文里'),
        ),
        if (d.nextIndex != null) ...[
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
              builder: (_) => StudyScreen(unitId: widget.unitId, index: d.nextIndex!),
            )),
            icon: const Icon(Icons.arrow_forward_rounded),
            label: Text('继续学第 ${d.nextIndex! + 1} 组'),
          ),
        ],
        const SizedBox(height: 10),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('返回')),
      ],
    );
  }
}
