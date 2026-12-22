// 课本短句练习：听写、中译英、挖空。
// 与课文听读、课外原句、金句闯关、纸笔听写分开。句子来自内容文件，须标明原创或非教材原文。
// 入口暂定与课文听读相同：打开单元即可练。是否改口径还待确认。

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../quote_rules.dart';
import '../short_sentence_rules.dart';
import '../speech.dart';
import '../theme.dart';
import '../widgets.dart';

class ShortSentenceScreen extends StatefulWidget {
  const ShortSentenceScreen({super.key, required this.unitId, required this.title});
  final int unitId;
  final String title;

  @override
  State<ShortSentenceScreen> createState() => _ShortSentenceScreenState();
}

class _ShortSentenceScreenState extends State<ShortSentenceScreen> {
  Future<ShortSentenceSet>? _future;
  Speech? _speech;
  ShortSentenceMode? _mode;
  var _index = 0;
  var _correct = 0;
  var _busy = false;
  var _finished = false;
  ShortSentenceCheck? _result;
  var _revealed = false;
  final _answer = TextEditingController();
  final _blanks = <TextEditingController>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _speech = AppScope.of(context).speech;
    _future ??= AppScope.of(context).api.shortSentences(widget.unitId);
  }

  @override
  void dispose() {
    _speech?.stop();
    _answer.dispose();
    for (final c in _blanks) {
      c.dispose();
    }
    super.dispose();
  }

  void _reload() {
    final next = AppScope.of(context).api.shortSentences(widget.unitId);
    setState(() {
      _future = next;
      _mode = null;
      _index = 0;
      _correct = 0;
      _finished = false;
      _result = null;
      _revealed = false;
      _answer.clear();
      for (final c in _blanks) {
        c.clear();
      }
    });
  }

  List<TextEditingController> _fields(int n) {
    while (_blanks.length < n) {
      _blanks.add(TextEditingController());
    }
    return _blanks;
  }

  void _speak(String text) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).speech.speak(text);
    });
  }

  void _start(ShortSentenceMode mode, ShortSentenceSet set) {
    setState(() {
      _mode = mode;
      _index = 0;
      _correct = 0;
      _finished = set.sentences.isEmpty;
      _result = null;
      _revealed = false;
      _answer.clear();
      for (final c in _blanks) {
        c.clear();
      }
    });
    if (mode == ShortSentenceMode.dictation && set.sentences.isNotEmpty) {
      _speak(set.sentences.first.plain);
    }
  }

  Future<void> _check(ShortSentenceSet set) async {
    final mode = _mode;
    if (mode == null || _busy || _index >= set.sentences.length) return;
    final line = set.sentences[_index];
    final parsed = parseShortSentence(line.text);
    final body = <String, Object?>{'mode': mode.name};
    if (mode == ShortSentenceMode.cloze) {
      final fields = _fields(parsed.forms.length);
      body['blanks'] = [for (var i = 0; i < parsed.forms.length; i++) fields[i].text];
    } else {
      body['text'] = _answer.text;
    }
    _busy = true;
    setState(() {});
    try {
      final checked = await AppScope.of(context).api.checkShortSentence(widget.unitId, line.key, body);
      if (!mounted) return;
      setState(() {
        _result = checked;
        _revealed = checked.correct;
        _busy = false;
        if (checked.correct) _correct++;
      });
    } catch (e) {
      _busy = false;
      if (mounted) {
        setState(() {});
        showError(context, e);
      }
    }
  }

  void _retry() {
    setState(() {
      _result = null;
      _revealed = false;
      _answer.clear();
      for (final c in _blanks) {
        c.clear();
      }
    });
  }

  void _next(ShortSentenceSet set) {
    if (_index + 1 >= set.sentences.length) {
      setState(() => _finished = true);
      return;
    }
    setState(() {
      _index++;
      _result = null;
      _revealed = false;
      _answer.clear();
      for (final c in _blanks) {
        c.clear();
      }
    });
    if (_mode == ShortSentenceMode.dictation) _speak(set.sentences[_index].plain);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.title} · 课本短句')),
      body: FutureBuilder<ShortSentenceSet>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorRetry(error: snap.error!, onRetry: _reload);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          return _body(snap.data!);
        },
      ),
    );
  }

  Widget _body(ShortSentenceSet set) {
    if (set.sentences.isEmpty) {
      return const PageBody(
        child: SurfaceCard(
          padding: EdgeInsets.all(24),
          child: Text('这一单元还没有课本短句。未获教材授权前，只使用内容文件里的原创示例，不放教材原文。'),
        ),
      );
    }
    if (_mode == null) return PageBody(child: _picker(set));
    if (_finished) return PageBody(child: _summary(set));
    return PageBody(child: _practice(set));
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

  Widget _picker(ShortSentenceSet set) {
    final text = Theme.of(context).textTheme;
    return ListView(children: [
      _note(set.notice),
      const SizedBox(height: 8),
      Text(set.unlockNote, style: text.bodySmall?.copyWith(color: AppColors.inkSecondary)),
      const SizedBox(height: 16),
      Text('选一种练法', style: text.headlineSmall),
      const SizedBox(height: 6),
      Text('本单元 ${set.sentences.length} 句。三种练法都用同一批短句。', style: text.bodyMedium?.copyWith(color: AppColors.inkSecondary)),
      const SizedBox(height: 14),
      for (final mode in shortSentenceModes) ...[
        SurfaceCard(
          padding: const EdgeInsets.all(18),
          onTap: () => _start(mode, set),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: AppColors.brandSoft, borderRadius: BorderRadius.circular(13)),
              child: Icon(_modeIcon(mode), color: AppColors.brandDark),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(shortSentenceModeTitle(mode), style: text.titleMedium),
                const SizedBox(height: 4),
                Text(shortSentenceModeHint(mode), style: text.bodySmall),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.inkMuted),
          ]),
        ),
        const SizedBox(height: 10),
      ],
    ]);
  }

  IconData _modeIcon(ShortSentenceMode mode) => switch (mode) {
        ShortSentenceMode.dictation => Icons.hearing_rounded,
        ShortSentenceMode.translate => Icons.translate_rounded,
        ShortSentenceMode.cloze => Icons.edit_note_rounded,
      };

  Widget _practice(ShortSentenceSet set) {
    final mode = _mode!;
    final line = set.sentences[_index];
    final parsed = parseShortSentence(line.text);
    final text = Theme.of(context).textTheme;
    return ListView(children: [
      _note(set.notice),
      const SizedBox(height: 12),
      Row(children: [
        StatusPill(label: shortSentenceModeTitle(mode)),
        const SizedBox(width: 8),
        StatusPill(
          label: '第 ${_index + 1}/${set.sentences.length} 句',
          background: AppColors.surfaceMuted,
          foreground: AppColors.inkSecondary,
        ),
      ]),
      const SizedBox(height: 12),
      Text(shortSentenceModeHint(mode), style: text.titleMedium),
      if (line.note != null) ...[
        const SizedBox(height: 4),
        Text(line.note!, style: text.bodySmall?.copyWith(color: AppColors.inkSecondary)),
      ],
      const SizedBox(height: 12),
      SurfaceCard(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (mode == ShortSentenceMode.dictation) ...[
            const Text('英文已隐藏，听完后写下来。', style: TextStyle(fontSize: 16, color: AppColors.inkSecondary, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => AppScope.of(context).speech.speak(line.plain),
              icon: const Icon(Icons.volume_up_rounded, size: 19),
              label: const Text('再听一遍'),
            ),
          ] else if (mode == ShortSentenceMode.translate) ...[
            Text(line.translation, style: const TextStyle(fontSize: 22, height: 1.45, fontWeight: FontWeight.w700, color: AppColors.ink)),
          ] else
            _cloze(parsed),
          if (mode == ShortSentenceMode.cloze) ...[
            const SizedBox(height: 12),
            Text(line.translation, style: text.bodyLarge?.copyWith(color: AppColors.inkSecondary)),
          ],
          if (_revealed && _result != null) ...[
            const SizedBox(height: 12),
            Text(
              _result!.expected,
              style: TextStyle(
                fontSize: 18,
                height: 1.45,
                fontWeight: FontWeight.w600,
                color: _result!.correct ? AppColors.success : AppColors.brandDark,
              ),
            ),
          ],
        ]),
      ),
      if (mode != ShortSentenceMode.cloze) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _answer,
          enabled: _result == null,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(hintText: '写出英文句子', border: OutlineInputBorder()),
        ),
      ],
      if (_result != null) ...[
        const SizedBox(height: 12),
        SurfaceCard(
          color: _result!.correct ? AppColors.successSoft : AppColors.dangerSoft,
          borderColor: _result!.correct ? AppColors.successBorder : AppColors.dangerBorder,
          shadow: false,
          padding: const EdgeInsets.all(16),
          child: Text(
            _result!.correct
                ? '写对了。大小写和多余空格不算错。'
                : _revealed
                    ? '正确答案在上面。可以再试一次，也可以先看下一句。'
                    : '还没对上。可以再试一次，或先看答案。大小写和多余空格不算错。',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: _result!.correct ? AppColors.success : AppColors.danger,
              height: 1.4,
            ),
          ),
        ),
      ],
      const SizedBox(height: 14),
      if (_result == null)
        FilledButton(onPressed: _busy ? null : () => _check(set), child: const Text('核对'))
      else ...[
        if (!_result!.correct) ...[
          OutlinedButton(onPressed: _retry, child: const Text('再试一次')),
          const SizedBox(height: 10),
          if (!_revealed) ...[
            OutlinedButton(onPressed: () => setState(() => _revealed = true), child: const Text('看答案')),
            const SizedBox(height: 10),
          ],
        ],
        FilledButton(
          onPressed: () => _next(set),
          child: Text(_index + 1 < set.sentences.length ? '下一句' : '完成'),
        ),
      ],
    ]);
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
              enabled: _result == null,
              textAlign: TextAlign.center,
              decoration: const InputDecoration(hintText: '____', isDense: true),
            ),
          ),
    ]);
  }

  Widget _summary(ShortSentenceSet set) {
    return ListView(children: [
      _note(set.notice),
      const SizedBox(height: 14),
      SurfaceCard(
        color: AppColors.successSoft,
        borderColor: AppColors.successBorder,
        shadow: false,
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            '${shortSentenceModeTitle(_mode!)}练完了',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: AppColors.success),
          ),
          const SizedBox(height: 8),
          Text('答对 $_correct / ${set.sentences.length} 句。这次练习不计入打卡，也不解锁其他模块。'),
          const SizedBox(height: 6),
          Text(set.unlockNote, style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
      const SizedBox(height: 14),
      FilledButton(
        onPressed: () => setState(() {
          _mode = null;
          _finished = false;
          _result = null;
          _revealed = false;
        }),
        child: const Text('换一种练法'),
      ),
    ]);
  }
}
