// 专项练习：看英选义 / 看义选英、连连看、纸笔听写、拼写。
// 从词表进入，练本组或已解锁的全部词。结果写回服务端。

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../practice_rules.dart';
import '../theme.dart';
import '../widgets.dart';
import 'exercises.dart';

Future<bool> _save(BuildContext context, {required int unitId, int? groupIndex, required String mode,
    required int correct, required int total, required int wrong, required int durationMs}) async {
  try {
    await AppScope.of(context).api.submitPractice(
          unitId: unitId, groupIndex: groupIndex, mode: mode, correct: correct, total: total, wrong: wrong,
          durationMs: durationMs,
        );
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

class _SaveFailed extends StatelessWidget {
  const _SaveFailed({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => CelebrationHero(
        icon: Icons.cloud_off_rounded,
        iconColor: AppColors.danger,
        haloColor: AppColors.dangerSoft,
        title: '结果没有保存',
        subtitleWidgets: const [
          Text('网络没有连上，这一次还不算完成。', textAlign: TextAlign.center),
        ],
        actions: [
          FilledButton(onPressed: onRetry, child: const Text('重新提交')),
        ],
      );
}

class _Done extends StatelessWidget {
  const _Done({required this.title, required this.lines});
  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return CelebrationHero(
      icon: Icons.emoji_events_rounded,
      iconColor: AppColors.amber,
      haloColor: AppColors.amberSoft,
      title: title,
      subtitleWidgets: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.canvas,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(children: [
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(line, style: text.titleMedium, textAlign: TextAlign.center),
              ),
          ]),
        ),
      ],
      actions: [
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('返回')),
      ],
    );
  }
}

String _accuracy(int correct, int total) {
  final pct = total == 0 ? 0 : (correct * 100 / total).round();
  return '正确率 $pct%（$correct/$total）';
}

/// 逐词的选择题或拼写
class DrillScreen extends StatefulWidget {
  const DrillScreen({super.key, required this.unitId, this.groupIndex, required this.words, required this.mode});
  final int unitId;
  final int? groupIndex;
  final List<Word> words;

  /// en2cn、cn2en 或 spell
  final String mode;

  @override
  State<DrillScreen> createState() => _DrillScreenState();
}

class _DrillScreenState extends State<DrillScreen> {
  int _i = 0;
  int _correct = 0;
  bool _done = false;
  bool _saved = false;
  bool _failed = false;
  final _watch = Stopwatch()..start();

  String get _title => switch (widget.mode) {
        'cn2en' => '看义选英',
        'spell' => '拼写',
        _ => '看英选义',
      };

  Future<void> _next(bool ok) async {
    if (ok) _correct++;
    if (_i + 1 < widget.words.length) {
      setState(() => _i++);
      return;
    }
    _commit();
  }

  Future<void> _commit() async {
    if (_saved) return;
    _saved = true;
    final total = widget.words.length;
    final correct = _correct;
    final ms = _watch.elapsedMilliseconds;
    final ok = await _save(context, unitId: widget.unitId, groupIndex: widget.groupIndex, mode: widget.mode,
        correct: correct, total: total, wrong: total - correct, durationMs: ms);
    if (!mounted) return;
    setState(() {
      if (ok) {
        _done = true;
        _failed = false;
      } else {
        _saved = false;
        _failed = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.words.isEmpty) {
      return const Scaffold(body: Center(child: Text('没有可练习的词')));
    }
    return Scaffold(
      appBar: AppBar(title: Text('$_title · ${_done ? widget.words.length : _i + 1}/${widget.words.length}')),
      body: _done
          ? _Done(title: '$_title结束', lines: [_accuracy(_correct, widget.words.length)])
          : _failed
              ? _SaveFailed(onRetry: _commit)
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: RoundedProgressBar(value: (_i + 1) / widget.words.length, height: 8),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      child: PageBody(
                        child: widget.mode == 'spell'
                            ? WriteStep(key: ValueKey(_i), word: widget.words[_i], onDone: _next)
                            : ChooseStep(
                                key: ValueKey(_i),
                                word: widget.words[_i],
                                askHeadword: widget.mode == 'cn2en',
                                allowGiveUp: true,
                                onDone: _next,
                              ),
                      ),
                    ),
                  ),
                ]),
    );
  }
}

/// 纸笔听写：只播放发音，学生在纸上写。不会写就揭开答案
class DictationScreen extends StatefulWidget {
  const DictationScreen({super.key, required this.unitId, this.groupIndex, required this.words});
  final int unitId;
  final int? groupIndex;
  final List<Word> words;

  @override
  State<DictationScreen> createState() => _DictationScreenState();
}

class _DictationScreenState extends State<DictationScreen> {
  int _i = 0;
  final _unknown = <int>{};
  bool _done = false;
  bool _saved = false;
  bool _failed = false;
  final _watch = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _speak());
  }

  void _speak() {
    if (!mounted || widget.words.isEmpty || _done) return;
    AppScope.of(context).speech.speak(widget.words[_i].headword);
  }

  void _go(int next) {
    setState(() => _i = next);
    _speak();
  }

  Future<void> _finish() async {
    if (_saved) return;
    _saved = true;
    final total = widget.words.length;
    final wrong = _unknown.length;
    final ms = _watch.elapsedMilliseconds;
    final ok = await _save(context, unitId: widget.unitId, groupIndex: widget.groupIndex, mode: 'dictation',
        correct: total - wrong, total: total, wrong: wrong, durationMs: ms);
    if (!mounted) return;
    setState(() {
      if (ok) {
        _done = true;
        _failed = false;
      } else {
        _saved = false;
        _failed = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.words.isEmpty) return const Scaffold(body: Center(child: Text('没有可听写的词')));
    if (_failed) return Scaffold(body: _SaveFailed(onRetry: _finish));
    if (_done) {
      final wrong = _unknown.length;
      return Scaffold(body: _Done(title: '听写结束', lines: ['写完 ${widget.words.length - wrong} 个 · 不会写 $wrong 个']));
    }
    final w = widget.words[_i];
    final revealed = _unknown.contains(w.id);
    final last = _i == widget.words.length - 1;
    return Scaffold(
      appBar: AppBar(title: Text('纸笔听写 · ${_i + 1}/${widget.words.length}')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: RoundedProgressBar(value: (_i + 1) / widget.words.length, height: 8),
            ),
          ),
        ),
        Expanded(
          child: PageBody(
            maxWidth: 540,
            child: Center(
              child: SurfaceCard(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Text(
                    '请在纸上写下听到的单词',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.inkSecondary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 26),
                  Center(
                    child: Container(
                      width: 112,
                      height: 112,
                      decoration: const BoxDecoration(color: AppColors.brandSoft, shape: BoxShape.circle),
                      child: Center(child: SpeakButton(text: w.headword, size: 46)),
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (revealed)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.amberSoft,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(children: [
                        Text(w.headword, style: Theme.of(context).textTheme.headlineMedium, textAlign: TextAlign.center),
                        const SizedBox(height: 4),
                        Text(w.meaning, style: Theme.of(context).textTheme.bodyLarge, textAlign: TextAlign.center),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
            child: Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
              OutlinedButton(onPressed: _i == 0 ? null : () => _go(_i - 1), child: const Text('上一个')),
              OutlinedButton.icon(onPressed: _speak, icon: const Icon(Icons.replay_rounded, size: 18), label: const Text('没听清')),
              OutlinedButton(
                onPressed: revealed ? null : () => setState(() => _unknown.add(w.id)),
                child: const Text('不会写'),
              ),
              FilledButton(onPressed: last ? _finish : () => _go(_i + 1), child: Text(last ? '完成' : '下一个')),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _LinkTile {
  _LinkTile(this.wordId, this.label, this.english);
  final int wordId;
  final String label;
  final bool english;
}

/// 连连看：限时把英文和中文配成对。点错可以继续，时间到按已配对数结算
class LinkScreen extends StatefulWidget {
  const LinkScreen({super.key, required this.unitId, this.groupIndex, required this.words});
  final int unitId;
  final int? groupIndex;
  final List<Word> words;

  @override
  State<LinkScreen> createState() => _LinkScreenState();
}

class _LinkScreenState extends State<LinkScreen> {
  late final List<_LinkTile> _tiles;
  final _gone = <int>{};
  int? _selected;
  int _wrong = 0;
  int? _hintId;
  late int _left;
  bool _done = false;
  bool _saved = false;
  bool _failed = false;
  bool _timeUp = false;
  Timer? _ticker;
  Timer? _hintTimer;
  final _watch = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    _tiles = [
      for (final w in widget.words) ...[
        _LinkTile(w.id, w.headword, true),
        _LinkTile(w.id, w.meaning, false),
      ],
    ]..shuffle();
    _left = linkTimeLimitSeconds(widget.words.length);
    if (widget.words.length >= 2) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _done) return;
        if (_left <= 1) {
          _timeUp = true;
          _finish();
        } else {
          setState(() => _left--);
        }
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _hintTimer?.cancel();
    super.dispose();
  }

  int get _matched => _gone.length ~/ 2;

  void _hint() {
    int? wordId;
    for (var i = 0; i < _tiles.length; i++) {
      if (!_gone.contains(i)) {
        wordId = _tiles[i].wordId;
        break;
      }
    }
    if (wordId == null) return;
    setState(() => _hintId = wordId);
    _hintTimer?.cancel();
    _hintTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _hintId = null);
    });
  }

  void _tap(int i) {
    if (_done || _gone.contains(i)) return;
    final sel = _selected;
    if (sel == null) {
      setState(() => _selected = i);
      return;
    }
    if (sel == i) {
      setState(() => _selected = null);
      return;
    }
    final a = _tiles[sel];
    final b = _tiles[i];
    if (a.wordId == b.wordId && a.english != b.english) {
      setState(() {
        _gone.add(sel);
        _gone.add(i);
        _selected = null;
        if (_hintId == a.wordId) _hintId = null;
      });
      final speak = a.english ? a.label : b.label;
      AppScope.of(context).speech.speak(speak);
      if (_matched == widget.words.length) _finish();
    } else {
      setState(() {
        _wrong++;
        _selected = null;
      });
    }
  }

  Future<void> _finish() async {
    if (_saved) return;
    _saved = true;
    _ticker?.cancel();
    _hintTimer?.cancel();
    final total = widget.words.length;
    final correct = _matched;
    final wrong = _wrong;
    final ms = _watch.elapsedMilliseconds;
    final ok = await _save(context, unitId: widget.unitId, groupIndex: widget.groupIndex, mode: 'link',
        correct: correct, total: total, wrong: wrong, durationMs: ms);
    if (!mounted) return;
    setState(() {
      if (ok) {
        _done = true;
        _failed = false;
      } else {
        _saved = false;
        _failed = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.words.length < 2) {
      return const Scaffold(body: Center(child: Text('至少需要 2 个词才能连连看')));
    }
    if (_failed) return Scaffold(body: _SaveFailed(onRetry: _finish));
    if (_done) {
      return Scaffold(body: _Done(title: '连连看结束', lines: [
        if (_timeUp) '时间到',
        '配对 $_matched/${widget.words.length}',
        if (_wrong > 0) '点错 $_wrong 次',
      ]));
    }
    final urgent = _left <= 10;
    return Scaffold(
      appBar: AppBar(
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.timer_outlined, size: 20, color: urgent ? AppColors.danger : AppColors.brandDark),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '连连看 · 剩余 $_left 秒',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: urgent ? AppColors.danger : AppColors.ink),
            ),
          ),
        ]),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              style: TextButton.styleFrom(backgroundColor: AppColors.amberSoft, foregroundColor: AppColors.amberInk),
              onPressed: _hint,
              icon: const Icon(Icons.lightbulb_outline_rounded, size: 18),
              label: const Text('提示'),
            ),
          ),
        ],
      ),
      body: PageBody(
        maxWidth: 880,
        child: SingleChildScrollView(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < _tiles.length; i++)
                if (!_gone.contains(i))
                  SizedBox(
                    width: isTablet(context) ? 176 : 156,
                    height: 68,
                    child: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        backgroundColor: _selected == i
                            ? AppColors.brand
                            : _hintId == _tiles[i].wordId
                                ? AppColors.amberSoft
                                : AppColors.surface,
                        foregroundColor: _selected == i
                            ? Colors.white
                            : _hintId == _tiles[i].wordId
                                ? AppColors.amberInk
                                : AppColors.ink,
                        side: BorderSide(
                          width: _selected == i || _hintId == _tiles[i].wordId ? 1.8 : 1.2,
                          color: _selected == i
                              ? AppColors.brandDark
                              : _hintId == _tiles[i].wordId
                                  ? AppColors.amber
                                  : _tiles[i].english
                                      ? AppColors.brandBorder
                                      : AppColors.border,
                        ),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: () => _tap(i),
                      child: Text(
                        _tiles[i].label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
