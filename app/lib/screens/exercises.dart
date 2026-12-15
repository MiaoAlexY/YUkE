// 单词主路径的各步练习：学（音节与图文）、选、拆、拼、写、课外原句、真题。
// 每个组件完成后调用 onDone(correct)；答错会显示正确答案，再让学生继续。

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

const _gap = SizedBox(height: 16);

TextStyle _wordStyle(BuildContext context) => TextStyle(
      fontSize: isTablet(context) ? 54 : 38,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.4,
      color: AppColors.ink,
    );

/// 发音按钮
class SpeakButton extends StatelessWidget {
  const SpeakButton({super.key, required this.text, this.size = 28});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: AppColors.brandSoft,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.brandBorder),
        ),
        child: IconButton(
          iconSize: size,
          color: AppColors.brandDark,
          tooltip: '发音',
          icon: const Icon(Icons.volume_up_rounded),
          onPressed: () => AppScope.of(context).speech.speak(text),
        ),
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
    final color = correct ? AppColors.success : AppColors.danger;
    final bg = correct ? AppColors.successSoft : AppColors.dangerSoft;
    final border = correct ? AppColors.successBorder : AppColors.dangerBorder;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(correct ? Icons.check_rounded : Icons.close_rounded, color: Colors.white, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                detail ?? (correct ? '答对了！' : '再记一记'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.ink, height: 1.45),
              ),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      FilledButton(
        autofocus: true,
        style: FilledButton.styleFrom(
          backgroundColor: correct ? AppColors.success : AppColors.brand,
        ),
        onPressed: onNext,
        child: const Text('继续'),
      ),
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
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      runSpacing: 6,
      children: [
        for (var i = 0; i < widget.syllables.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text('·', style: style.copyWith(color: AppColors.inkMuted, fontWeight: FontWeight.w400)),
            ),
          Semantics(
            button: true,
            label: '朗读音节 ${widget.syllables[i]}',
            child: GestureDetector(
              onTap: () => _tap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _active == i
                      ? (i.isEven ? AppColors.brandSoft : AppColors.aiSoft)
                      : AppColors.canvas,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _active == i
                        ? (i.isEven ? AppColors.brand : AppColors.ai)
                        : AppColors.border,
                  ),
                ),
                child: Text(
                  widget.syllables[i],
                  style: style.copyWith(color: i.isEven ? AppColors.brandDark : AppColors.ai),
                ),
              ),
            ),
          ),
        ],
      ],
    );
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
      SurfaceCard(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // 图文点读：点图片发音
          GestureDetector(
            onTap: () => speech.speak(w.headword),
            child: AspectRatio(
              aspectRatio: isTablet(context) ? 2.5 : 1.9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: w.image != null
                    ? Image.network(w.image!, fit: BoxFit.cover, errorBuilder: (_, _, _) => _ImagePlaceholder(w.headword))
                    : _ImagePlaceholder(w.headword),
              ),
            ),
          ),
          const SizedBox(height: 22),
          SyllableWord(syllables: w.syllables, audios: w.syllableAudio),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (w.phonetic != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  w.phonetic!,
                  style: text.titleMedium?.copyWith(color: AppColors.inkSecondary, fontWeight: FontWeight.w500),
                ),
              ),
            const SizedBox(width: 10),
            SpeakButton(text: w.headword),
          ]),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.brandSoft.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '${w.pos ?? ''} ${w.meaning}'.trim(),
              style: text.headlineSmall?.copyWith(color: AppColors.ink),
              textAlign: TextAlign.center,
            ),
          ),
        ]),
      ),
      if (w.exampleEn != null) ...[
        const SizedBox(height: 14),
        SurfaceCard(
          padding: const EdgeInsets.all(16),
          shadow: false,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 4,
              height: 44,
              margin: const EdgeInsets.only(top: 2, right: 12),
              decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(99)),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(w.exampleEn!, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.ink, height: 1.45)),
                if (w.exampleCn != null) ...[
                  const SizedBox(height: 4),
                  Text(w.exampleCn!, style: text.bodyMedium),
                ],
              ]),
            ),
            const SizedBox(width: 8),
            SpeakButton(text: w.exampleEn!, size: 22),
          ]),
        ),
      ],
      const SizedBox(height: 22),
      FilledButton.icon(
        onPressed: widget.onDone,
        icon: const Icon(Icons.arrow_forward_rounded),
        label: const Text('记住了，去练习'),
      ),
    ]);
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder(this.word);
  final String word;

  @override
  Widget build(BuildContext context) {
    final initial = word.trim().isEmpty ? 'A' : word.trim()[0].toUpperCase();
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE5F6F4), Color(0xFFD8EFEF), Color(0xFFEEF1FE)],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            right: -18,
            bottom: -24,
            child: Text(
              initial,
              style: TextStyle(
                fontSize: 132,
                fontWeight: FontWeight.w700,
                color: AppColors.brand.withValues(alpha: 0.09),
              ),
            ),
          ),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                shape: BoxShape.circle,
                boxShadow: const [AppColors.cardShadow],
              ),
              child: const Icon(Icons.volume_up_rounded, size: 28, color: AppColors.brand),
            ),
            const SizedBox(height: 10),
            const Text(
              '配图待教研提供 · 点击发音',
              style: TextStyle(color: AppColors.brandDark, fontWeight: FontWeight.w600, fontSize: 13.5),
            ),
          ]),
        ],
      ),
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
      SurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(children: [
          Text(
            askEn ? '选出正确的英文单词' : '选出正确的中文意思',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.inkSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          if (askEn)
            Text(
              '${w.pos ?? ''} ${w.meaning}'.trim(),
              style: Theme.of(context).textTheme.headlineMedium,
              textAlign: TextAlign.center,
            )
          else
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(child: Text(w.headword, style: _wordStyle(context), textAlign: TextAlign.center)),
              const SizedBox(width: 12),
              SpeakButton(text: w.headword),
            ]),
        ]),
      ),
      _gap,
      for (final c in options)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(58),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              backgroundColor: !answered
                  ? AppColors.surface
                  : c == answer
                      ? AppColors.successSoft
                      : c == _picked
                          ? AppColors.dangerSoft
                          : AppColors.surface,
              foregroundColor: !answered
                  ? AppColors.ink
                  : c == answer
                      ? AppColors.success
                      : c == _picked
                          ? AppColors.danger
                          : AppColors.inkMuted,
              disabledForegroundColor: c == answer
                  ? AppColors.success
                  : c == _picked
                      ? AppColors.danger
                      : AppColors.inkMuted,
              side: BorderSide(
                width: answered && (c == answer || c == _picked) ? 1.8 : 1.2,
                color: !answered
                    ? AppColors.border
                    : c == answer
                        ? AppColors.success
                        : c == _picked
                            ? AppColors.danger
                            : AppColors.border,
              ),
            ),
            onPressed: answered
                ? null
                : () {
                    setState(() => _picked = c);
                    if (c != answer) AppScope.of(context).api.reportMistake(w.id);
                  },
            child: Text(c, textAlign: TextAlign.center),
          ),
        ),
      if (widget.allowGiveUp && !answered) ...[
        const SizedBox(height: 4),
        TextButton(
          onPressed: () {
            AppScope.of(context).api.reportMistake(w.id);
            setState(() => _gaveUp = true);
          },
          child: const Text('不会，直接看答案'),
        ),
      ],
      if (answered) ...[
        const SizedBox(height: 8),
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
    final tileFont = isTablet(context) ? 28.0 : 22.0;
    final built = _built();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SurfaceCard(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            syll ? '听发音，按顺序点出音节' : '听发音，用字母块拼出单词',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.inkSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            SpeakButton(text: widget.word.headword, size: 32),
            const SizedBox(width: 12),
            Flexible(
              child: Text(widget.word.meaning, style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
            ),
          ]),
          const SizedBox(height: 18),
          // 已拼出的部分
          Container(
            constraints: const BoxConstraints(minHeight: 78),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _result == null
                  ? AppColors.canvas
                  : _result!
                      ? AppColors.successSoft
                      : AppColors.dangerSoft,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                width: 1.5,
                color: _result == null
                    ? AppColors.brandBorder
                    : _result!
                        ? AppColors.success
                        : AppColors.danger,
              ),
            ),
            child: Text(
              built,
              style: _wordStyle(context).copyWith(
                color: _result == null ? AppColors.ink : _result! ? AppColors.success : AppColors.danger,
              ),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 18),
      Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
        for (var i = 0; i < _tiles.length; i++)
          SizedBox(
            height: tileFont * 2.35,
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: Size(syll ? 76 : 56, tileFont * 2.35),
                padding: EdgeInsets.symmetric(horizontal: syll ? 20 : 14),
                backgroundColor: AppColors.surface,
                foregroundColor: AppColors.ink,
                disabledBackgroundColor: AppColors.surfaceMuted,
                disabledForegroundColor: AppColors.inkMuted.withValues(alpha: 0.45),
                side: BorderSide(color: _picked.contains(i) ? Colors.transparent : AppColors.border, width: 1.2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _picked.contains(i) || _result != null ? null : () => _tap(i),
              child: Text(_tiles[i], style: TextStyle(fontSize: tileFont, fontWeight: FontWeight.w700)),
            ),
          ),
      ]),
      _gap,
      if (_result == null && _picked.isNotEmpty)
        Center(
          child: TextButton.icon(
            onPressed: () => setState(_picked.removeLast),
            icon: const Icon(Icons.undo_rounded),
            label: const Text('撤销一步'),
          ),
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
        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AppColors.ink),
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w400, color: AppColors.inkMuted),
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        ),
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
          icon: Icon(_spellKb ? Icons.keyboard_outlined : Icons.grid_view_rounded, size: 18),
          label: Text(_spellKb ? '切换系统键盘' : '切换助拼键盘'),
        ),
      ),
      if (_spellKb && widget.enabled) ...[
        SpellKeyboard(onKey: _insert, onBackspace: _backspace),
        const SizedBox(height: 14),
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
      SurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        child: Column(children: [
          const Text(
            '写出这个单词',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.inkSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            SpeakButton(text: w.headword, size: 32),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                '${w.pos ?? ''} ${w.meaning}'.trim(),
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
            ),
          ]),
        ]),
      ),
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
    const big = TextStyle(fontSize: 22, height: 1.55, color: AppColors.ink);
    if (!_filling) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Center(
          child: StatusPill(label: '读一读课外原句', icon: Icons.auto_stories_rounded),
        ),
        _gap,
        SurfaceCard(
          padding: const EdgeInsets.all(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(style: big, children: [
              TextSpan(text: s.before),
              TextSpan(
                text: s.answer,
                style: const TextStyle(
                  color: AppColors.brandDark,
                  fontWeight: FontWeight.w700,
                  backgroundColor: AppColors.brandSoft,
                ),
              ),
              TextSpan(text: s.after),
            ])),
            if (s.translation != null) ...[
              const SizedBox(height: 12),
              Text(s.translation!, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.inkSecondary)),
            ],
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerRight, child: SpeakButton(text: s.full, size: 22)),
          ]),
        ),
        if (s.explanation != null) ...[
          const SizedBox(height: 14),
          if (_showExplain)
            SurfaceCard(
              color: AppColors.aiSoft,
              borderColor: AppColors.aiBorder,
              shadow: false,
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  Icon(Icons.auto_awesome_rounded, color: AppColors.ai, size: 20),
                  SizedBox(width: 6),
                  Text('AI 讲解', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ai, fontSize: 15)),
                ]),
                const SizedBox(height: 10),
                Typewriter(text: s.explanation!, style: const TextStyle(fontSize: 16.5, height: 1.55, color: AppColors.ink)),
              ]),
            )
          else
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.ai,
                side: const BorderSide(color: AppColors.aiBorder, width: 1.4),
                backgroundColor: AppColors.aiSoft.withValues(alpha: 0.55),
              ),
              onPressed: () => setState(() => _showExplain = true),
              icon: const Icon(Icons.auto_awesome_rounded),
              label: const Text('AI 讲解'),
            ),
        ],
        const SizedBox(height: 22),
        FilledButton.icon(
          onPressed: () => setState(() => _filling = true),
          icon: const Icon(Icons.edit_rounded, size: 20),
          label: const Text('去填空'),
        ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Center(
        child: StatusPill(label: '把句子补完整', icon: Icons.edit_note_rounded),
      ),
      _gap,
      SurfaceCard(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(TextSpan(style: big, children: [
            TextSpan(text: s.before),
            TextSpan(
              text: _result == null ? ' ______ ' : s.answer,
              style: TextStyle(
                color: _result == null ? AppColors.brand : _result! ? AppColors.success : AppColors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
            TextSpan(text: s.after),
          ])),
          if (s.translation != null) ...[
            const SizedBox(height: 10),
            Text(s.translation!, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ]),
      ),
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
      Center(
        child: StatusPill(
          label: q.isChoice ? '真题 · 单项选择' : '真题 · 拼写',
          icon: Icons.quiz_rounded,
          background: AppColors.amberSoft,
          foreground: AppColors.amberInk,
        ),
      ),
      _gap,
      SurfaceCard(
        padding: const EdgeInsets.all(22),
        child: Text(q.stem, style: const TextStyle(fontSize: 21, height: 1.55, color: AppColors.ink, fontWeight: FontWeight.w500)),
      ),
      _gap,
      if (q.isChoice)
        for (final o in q.options ?? const <String>[])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(58),
                backgroundColor: r == null
                    ? AppColors.surface
                    : o == r.answer
                        ? AppColors.successSoft
                        : o == _picked
                            ? AppColors.dangerSoft
                            : AppColors.surface,
                foregroundColor: r == null
                    ? AppColors.ink
                    : o == r.answer
                        ? AppColors.success
                        : o == _picked
                            ? AppColors.danger
                            : AppColors.inkMuted,
                disabledForegroundColor: o == r?.answer
                    ? AppColors.success
                    : o == _picked
                        ? AppColors.danger
                        : AppColors.inkMuted,
                side: BorderSide(
                  width: r != null && (o == r.answer || o == _picked) ? 1.8 : 1.2,
                  color: r == null
                      ? AppColors.border
                      : o == r.answer
                          ? AppColors.success
                          : o == _picked
                              ? AppColors.danger
                              : AppColors.border,
                ),
              ),
              onPressed: r == null && !_busy ? () => _submit(o) : null,
              child: Text(o, textAlign: TextAlign.center),
            ),
          )
      else
        SpellInput(enabled: r == null && !_busy, onSubmit: _submit),
      if (r != null) ...[
        const SizedBox(height: 8),
        _Feedback(
          correct: r.correct,
          detail: [if (!r.correct) '正确答案：${r.answer}，已记入错题本', ?r.analysis].join('\n'),
          onNext: () => widget.onDone(r.correct),
        ),
      ],
    ]);
  }
}
