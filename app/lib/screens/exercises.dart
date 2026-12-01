// 单词主路径的各步练习：学（音节与图文）、选、拆、拼、写、课外原句、真题。
// 每个组件完成后调用 onDone(correct)；答错会显示正确答案，再让学生继续。

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../widgets.dart';

const _gap = SizedBox(height: 16);

TextStyle _wordStyle(BuildContext context) => TextStyle(
      fontSize: isTablet(context) ? 56 : 40,
      fontWeight: FontWeight.w600,
      color: Theme.of(context).colorScheme.onSurface,
    );

/// 发音按钮
class SpeakButton extends StatelessWidget {
  const SpeakButton({super.key, required this.text, this.size = 32});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
        iconSize: size,
        tooltip: '发音',
        icon: const Icon(Icons.volume_up),
        onPressed: () => AppScope.of(context).speech.speak(text),
      );
}

/// 答题后的反馈条与继续按钮
class _Feedback extends StatelessWidget {
  const _Feedback({required this.correct, required this.onNext, this.detail});
  final bool correct;
  final VoidCallback onNext;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final color = correct ? Colors.green : Colors.red;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(correct ? Icons.check_circle : Icons.cancel, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(detail ?? (correct ? '答对了！' : '再记一记'), style: const TextStyle(fontSize: 17))),
        ]),
      ),
      const SizedBox(height: 12),
      FilledButton(autofocus: true, onPressed: onNext, child: const Text('继续')),
    ]);
  }
}

/// 音节分隔展示：com · pu · ter。点一下就读这一段：有教研切片就播切片，否则用系统 TTS。
class SyllableWord extends StatefulWidget {
  const SyllableWord({super.key, required this.syllables, this.audios = const []});
  final List<String> syllables;
  final List<String> audios;

  @override
  State<SyllableWord> createState() => _SyllableWordState();
}

class _SyllableWordState extends State<SyllableWord> {
  int? _active;

  Future<void> _tap(int i) async {
    setState(() => _active = i);
    final text = widget.syllables[i];
    final url = i < widget.audios.length ? widget.audios[i].trim() : '';
    final scope = AppScope.of(context);
    if (url.isNotEmpty) {
      try {
        await scope.voice.stopPlayback();
        await scope.voice.play(url);
        return;
      } catch (_) {}
    }
    await scope.speech.speak(text);
  }

  @override
  Widget build(BuildContext context) {
    final style = _wordStyle(context);
    final scheme = Theme.of(context).colorScheme;
    return Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
      for (var i = 0; i < widget.syllables.length; i++) ...[
        if (i > 0) Text('·', style: style.copyWith(color: scheme.outlineVariant)),
        Semantics(
          button: true,
          label: '朗读音节 ${widget.syllables[i]}',
          child: GestureDetector(
            onTap: () => _tap(i),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: _active == i ? scheme.primaryContainer : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(widget.syllables[i], style: style.copyWith(color: i.isEven ? scheme.primary : scheme.tertiary)),
            ),
          ),
        ),
      ],
    ]);
  }
}

/// 学：音节拆分 + 图文点读
class LearnStep extends StatefulWidget {
  const LearnStep({super.key, required this.word, required this.onDone});
  final Word word;
  final VoidCallback onDone;

  @override
  State<LearnStep> createState() => _LearnStepState();
}

class _LearnStepState extends State<LearnStep> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).speech.speak(widget.word.headword);
    });
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.word;
    final text = Theme.of(context).textTheme;
    final speech = AppScope.of(context).speech;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // 图文点读：点图片发音
      GestureDetector(
        onTap: () => speech.speak(w.headword),
        child: AspectRatio(
          aspectRatio: isTablet(context) ? 2.4 : 1.8,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: w.image != null
                ? Image.network(w.image!, fit: BoxFit.cover, errorBuilder: (_, _, _) => _ImagePlaceholder(w.headword))
                : _ImagePlaceholder(w.headword),
          ),
        ),
      ),
      _gap,
      SyllableWord(syllables: w.syllables, audios: w.syllableAudio),
      const SizedBox(height: 4),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (w.phonetic != null) Text(w.phonetic!, style: text.titleLarge),
        const SizedBox(width: 8),
        SpeakButton(text: w.headword),
      ]),
      const SizedBox(height: 8),
      Text('${w.pos ?? ''} ${w.meaning}', style: text.headlineSmall, textAlign: TextAlign.center),
      if (w.exampleEn != null) ...[
        _gap,
        Card(
          child: ListTile(
            title: Text(w.exampleEn!, style: const TextStyle(fontSize: 18)),
            subtitle: w.exampleCn != null ? Text(w.exampleCn!) : null,
            trailing: SpeakButton(text: w.exampleEn!, size: 24),
          ),
        ),
      ],
      const SizedBox(height: 24),
      FilledButton(onPressed: widget.onDone, child: const Text('记住了，去练习')),
    ]);
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder(this.word);
  final String word;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.secondaryContainer,
      alignment: Alignment.center,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.image_outlined, size: 48, color: scheme.onSecondaryContainer),
        const SizedBox(height: 4),
        Text('配图待教研提供 · 点击发音', style: TextStyle(color: scheme.onSecondaryContainer)),
      ]),
    );
  }
}

/// 选：默认看英文选中文。专项练习可反过来看义选英，并允许「不会，直接看答案」
class ChooseStep extends StatefulWidget {
  const ChooseStep({super.key, required this.word, required this.onDone, this.askHeadword = false, this.allowGiveUp = false});
  final Word word;
  final ValueChanged<bool> onDone;
  final bool askHeadword;
  final bool allowGiveUp;

  @override
  State<ChooseStep> createState() => _ChooseStepState();
}

class _ChooseStepState extends State<ChooseStep> {
  String? _picked;
  bool _gaveUp = false;

  @override
  Widget build(BuildContext context) {
    final w = widget.word;
    final askEn = widget.askHeadword;
    final answer = askEn ? w.headword : w.meaning;
    final options = askEn ? w.headwordChoices : w.choices;
    final answered = _gaveUp || _picked != null;
    final correct = !_gaveUp && _picked == answer;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(askEn ? '选出正确的英文单词' : '选出正确的中文意思', style: const TextStyle(fontSize: 18), textAlign: TextAlign.center),
      _gap,
      if (askEn)
        Text('${w.pos ?? ''} ${w.meaning}'.trim(), style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center)
      else
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Flexible(child: Text(w.headword, style: _wordStyle(context))),
          const SizedBox(width: 8),
          SpeakButton(text: w.headword),
        ]),
      _gap,
      for (final c in options)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor: !answered
                  ? null
                  : c == answer
                      ? Colors.green.withValues(alpha: 0.15)
                      : c == _picked
                          ? Colors.red.withValues(alpha: 0.15)
                          : null,
            ),
            onPressed: answered
                ? null
                : () {
                    setState(() => _picked = c);
                    if (c != answer) AppScope.of(context).api.reportMistake(w.id);
                  },
            child: Text(c),
          ),
        ),
      if (widget.allowGiveUp && !answered) ...[
        _gap,
        OutlinedButton(
          onPressed: () {
            AppScope.of(context).api.reportMistake(w.id);
            setState(() => _gaveUp = true);
          },
          child: const Text('不会，直接看答案'),
        ),
      ],
      if (answered) ...[
        _gap,
        _Feedback(correct: correct, detail: correct ? null : '正确答案：$answer', onNext: () => widget.onDone(correct)),
      ],
    ]);
  }
}

/// 拆 / 拼：听发音，按顺序点击打乱的块（音节块或字母块）
class TileStep extends StatefulWidget {
  const TileStep({super.key, required this.word, required this.mode, required this.onDone});
  final Word word;
  final TileMode mode;
  final ValueChanged<bool> onDone;

  @override
  State<TileStep> createState() => _TileStepState();
}

enum TileMode { syllables, letters }

class _TileStepState extends State<TileStep> {
  late List<String> _target;
  late List<String> _tiles;
  final List<int> _picked = [];
  bool? _result;

  @override
  void initState() {
    super.initState();
    final w = widget.word;
    final r = Random();
    if (widget.mode == TileMode.syllables) {
      _target = w.syllables;
      _tiles = [...w.syllables]..shuffle(r);
    } else {
      // 只拼字母；短语里的空格、连字符、撇号直接显示，不做成字母块
      _target = w.headword.split('').where(_isLetter).toList();
      // 加两个干扰字母
      const letters = 'abcdefghijklmnopqrstuvwxyz';
      _tiles = [..._target, letters[r.nextInt(26)], letters[r.nextInt(26)]]..shuffle(r);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).speech.speak(w.headword);
    });
  }

  static bool _isLetter(String ch) => RegExp(r'[A-Za-z]').hasMatch(ch);

  /// 已拼出的部分。字母模式下按单词原样插入空格、连字符等固定字符。
  String _built() {
    final picked = [for (final j in _picked) _tiles[j]];
    if (widget.mode == TileMode.syllables) return picked.join(' · ');
    final out = StringBuffer();
    var k = 0;
    for (final ch in widget.word.headword.split('')) {
      if (!_isLetter(ch)) {
        if (k > 0) out.write(ch);
      } else if (k < picked.length) {
        out.write(picked[k++]);
      } else {
        break;
      }
    }
    return out.toString();
  }

  void _tap(int i) {
    if (_result != null || _picked.contains(i)) return;
    setState(() => _picked.add(i));
    if (_picked.length == _target.length) {
      final built = _picked.map((j) => _tiles[j]).join();
      final ok = built == _target.join();
      if (!ok) AppScope.of(context).api.reportMistake(widget.word.id);
      setState(() => _result = ok);
    }
  }

  @override
  Widget build(BuildContext context) {
    final syll = widget.mode == TileMode.syllables;
    final tileFont = isTablet(context) ? 30.0 : 24.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(syll ? '听发音，按顺序点出音节' : '听发音，用字母块拼出单词', style: const TextStyle(fontSize: 18), textAlign: TextAlign.center),
      _gap,
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        SpeakButton(text: widget.word.headword, size: 40),
        const SizedBox(width: 12),
        Text(widget.word.meaning, style: Theme.of(context).textTheme.titleLarge),
      ]),
      _gap,
      // 已拼出的部分
      Container(
        constraints: const BoxConstraints(minHeight: 72),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.outline, width: 2)),
        ),
        child: Text(
          _built(),
          style: _wordStyle(context).copyWith(
            color: _result == null ? null : _result! ? Colors.green : Colors.red,
          ),
        ),
      ),
      _gap,
      Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
        for (var i = 0; i < _tiles.length; i++)
          SizedBox(
            height: tileFont * 2.2,
            child: FilledButton.tonal(
              onPressed: _picked.contains(i) || _result != null ? null : () => _tap(i),
              child: Text(_tiles[i], style: TextStyle(fontSize: tileFont)),
            ),
          ),
      ]),
      _gap,
      if (_result == null && _picked.isNotEmpty)
        TextButton.icon(
          onPressed: () => setState(_picked.removeLast),
          icon: const Icon(Icons.undo),
          label: const Text('撤销一步'),
        ),
      if (_result != null)
        _Feedback(
          correct: _result!,
          detail: _result! ? null : '正确：${syll ? _target.join(' · ') : widget.word.headword}',
          onNext: () => widget.onDone(_result!),
        ),
    ]);
  }
}

/// 拼写输入框：可在助拼键盘与系统键盘之间切换
class SpellInput extends StatefulWidget {
  const SpellInput({super.key, required this.onSubmit, this.enabled = true, this.hint = '输入单词'});
  final ValueChanged<String> onSubmit;
  final bool enabled;
  final String hint;

  @override
  State<SpellInput> createState() => _SpellInputState();
}

class _SpellInputState extends State<SpellInput> {
  final _c = TextEditingController();
  final _focus = FocusNode();
  bool _spellKb = true;

  void _insert(String s) {
    final sel = _c.selection;
    final start = sel.isValid ? sel.start : _c.text.length;
    final end = sel.isValid ? sel.end : _c.text.length;
    final t = _c.text.replaceRange(start, end, s);
    _c.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: start + s.length));
  }

  void _backspace() {
    final sel = _c.selection;
    final pos = sel.isValid ? sel.start : _c.text.length;
    if (sel.isValid && !sel.isCollapsed) {
      _insert('');
    } else if (pos > 0) {
      _c.value = TextEditingValue(
        text: _c.text.replaceRange(pos - 1, pos, ''),
        selection: TextSelection.collapsed(offset: pos - 1),
      );
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _c,
        focusNode: _focus,
        enabled: widget.enabled,
        readOnly: _spellKb, // 助拼键盘模式下不弹系统键盘
        showCursor: true,
        autofocus: !_spellKb,
        autocorrect: false,
        enableSuggestions: false,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 28),
        decoration: InputDecoration(hintText: widget.hint, border: const OutlineInputBorder()),
        onSubmitted: widget.enabled ? widget.onSubmit : null,
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: widget.enabled
              ? () {
                  setState(() => _spellKb = !_spellKb);
                  if (!_spellKb) _focus.requestFocus();
                }
              : null,
          icon: Icon(_spellKb ? Icons.keyboard : Icons.grid_view),
          label: Text(_spellKb ? '切换系统键盘' : '切换助拼键盘'),
        ),
      ),
      if (_spellKb && widget.enabled) ...[
        SpellKeyboard(onKey: _insert, onBackspace: _backspace),
        const SizedBox(height: 12),
      ],
      FilledButton(onPressed: widget.enabled ? () => widget.onSubmit(_c.text) : null, child: const Text('提交')),
    ]);
  }
}

/// 写：看中文和听发音，拼写整个单词
class WriteStep extends StatefulWidget {
  const WriteStep({super.key, required this.word, required this.onDone});
  final Word word;
  final ValueChanged<bool> onDone;

  @override
  State<WriteStep> createState() => _WriteStepState();
}

class _WriteStepState extends State<WriteStep> {
  bool? _result;

  @override
  Widget build(BuildContext context) {
    final w = widget.word;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('写出这个单词', style: TextStyle(fontSize: 18), textAlign: TextAlign.center),
      _gap,
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        SpeakButton(text: w.headword, size: 40),
        const SizedBox(width: 12),
        Flexible(child: Text('${w.pos ?? ''} ${w.meaning}', style: Theme.of(context).textTheme.headlineSmall)),
      ]),
      _gap,
      SpellInput(
        enabled: _result == null,
        onSubmit: (v) {
          if (v.trim().isEmpty) return;
          final ok = answerMatches(v, w.headword);
          if (!ok) AppScope.of(context).api.reportMistake(w.id);
          setState(() => _result = ok);
        },
      ),
      if (_result != null) ...[
        _gap,
        _Feedback(correct: _result!, detail: _result! ? null : '正确拼写：${w.headword}', onNext: () => widget.onDone(_result!)),
      ],
    ]);
  }
}

/// 打字机效果展示文本（预生成的 AI 讲解）
class Typewriter extends StatefulWidget {
  const Typewriter({super.key, required this.text, this.style});
  final String text;
  final TextStyle? style;

  @override
  State<Typewriter> createState() => _TypewriterState();
}

class _TypewriterState extends State<Typewriter> {
  int _n = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 30), (t) {
      if (_n >= widget.text.length) {
        t.cancel();
      } else {
        setState(() => _n++);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => setState(() => _n = widget.text.length), // 点击直接显示全部
        child: Text(widget.text.substring(0, _n), style: widget.style),
      );
}

/// 课外原句：先读句子与 AI 讲解，再挖空填写
class SentenceStep extends StatefulWidget {
  const SentenceStep({super.key, required this.sentence, required this.onDone});
  final Sentence sentence;
  final ValueChanged<bool> onDone;

  @override
  State<SentenceStep> createState() => _SentenceStepState();
}

class _SentenceStepState extends State<SentenceStep> {
  bool _showExplain = false;
  bool _filling = false;
  bool? _result;

  @override
  Widget build(BuildContext context) {
    final s = widget.sentence;
    final scheme = Theme.of(context).colorScheme;
    const big = TextStyle(fontSize: 22, height: 1.5);
    if (!_filling) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('读一读课外原句', style: TextStyle(fontSize: 18), textAlign: TextAlign.center),
        _gap,
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(style: big, children: [
                TextSpan(text: s.before),
                TextSpan(text: s.answer, style: TextStyle(color: scheme.primary, fontWeight: FontWeight.bold)),
                TextSpan(text: s.after),
              ])),
              if (s.translation != null) ...[const SizedBox(height: 8), Text(s.translation!)],
              Align(alignment: Alignment.centerRight, child: SpeakButton(text: s.full, size: 24)),
            ]),
          ),
        ),
        if (s.explanation != null) ...[
          if (_showExplain)
            Card(
              color: scheme.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [Icon(Icons.auto_awesome), SizedBox(width: 6), Text('AI 讲解')]),
                  const SizedBox(height: 8),
                  Typewriter(text: s.explanation!, style: const TextStyle(fontSize: 17, height: 1.5)),
                ]),
              ),
            )
          else
            OutlinedButton.icon(
              onPressed: () => setState(() => _showExplain = true),
              icon: const Icon(Icons.auto_awesome),
              label: const Text('AI 讲解'),
            ),
        ],
        const SizedBox(height: 24),
        FilledButton(onPressed: () => setState(() => _filling = true), child: const Text('去填空')),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('把句子补完整', style: TextStyle(fontSize: 18), textAlign: TextAlign.center),
      _gap,
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text.rich(TextSpan(style: big, children: [
            TextSpan(text: s.before),
            TextSpan(
              text: _result == null ? ' ______ ' : s.answer,
              style: TextStyle(color: _result == null ? scheme.outline : _result! ? Colors.green : Colors.red, fontWeight: FontWeight.bold),
            ),
            TextSpan(text: s.after),
          ])),
        ),
      ),
      if (s.translation != null) Text(s.translation!, textAlign: TextAlign.center),
      _gap,
      SpellInput(
        enabled: _result == null,
        hint: '填入单词（注意词形）',
        onSubmit: (v) {
          if (v.trim().isEmpty) return;
          final ok = answerMatches(v, s.answer);
          if (!ok) AppScope.of(context).api.reportMistake(s.wordId);
          setState(() => _result = ok);
        },
      ),
      if (_result != null) ...[
        _gap,
        _Feedback(correct: _result!, detail: _result! ? null : '正确答案：${s.answer}', onNext: () => widget.onDone(_result!)),
      ],
    ]);
  }
}

/// 真题互动：选择题与拼写题，由服务端判定并记录错题
class QuestionStep extends StatefulWidget {
  const QuestionStep({super.key, required this.question, required this.onDone});
  final Question question;
  final ValueChanged<bool> onDone;

  @override
  State<QuestionStep> createState() => _QuestionStepState();
}

class _QuestionStepState extends State<QuestionStep> {
  String? _picked;
  AnswerResult? _result;
  bool _busy = false;

  Future<void> _submit(String answer) async {
    if (_busy || _result != null || answer.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _picked = answer;
    });
    try {
      final r = await AppScope.of(context).api.answer(widget.question.id, answer);
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) {
        setState(() => _picked = null);
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    final r = _result;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(q.isChoice ? '真题 · 单项选择' : '真题 · 拼写', style: const TextStyle(fontSize: 18), textAlign: TextAlign.center),
      _gap,
      Card(child: Padding(padding: const EdgeInsets.all(20), child: Text(q.stem, style: const TextStyle(fontSize: 22, height: 1.5)))),
      _gap,
      if (q.isChoice)
        for (final o in q.options ?? const <String>[])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                backgroundColor: r == null
                    ? null
                    : o == r.answer
                        ? Colors.green.withValues(alpha: 0.15)
                        : o == _picked
                            ? Colors.red.withValues(alpha: 0.15)
                            : null,
              ),
              onPressed: r == null && !_busy ? () => _submit(o) : null,
              child: Text(o),
            ),
          )
      else
        SpellInput(enabled: r == null && !_busy, onSubmit: _submit),
      if (r != null) ...[
        _gap,
        _Feedback(
          correct: r.correct,
          detail: [if (!r.correct) '正确答案：${r.answer}，已记入错题本', ?r.analysis].join('\n'),
          onNext: () => widget.onDone(r.correct),
        ),
      ],
    ]);
  }
}
