// 词表：无遮盖 / 遮中文 / 遮英文，并进入专项练习。
// 只展开已解锁的组；未解锁的组显示锁，不展示释义。

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../widgets.dart';
import 'exercises.dart';
import 'practice.dart';

enum _Cover { none, zh, en }

class WordListScreen extends StatefulWidget {
  const WordListScreen({super.key, required this.unitId});
  final int unitId;

  @override
  State<WordListScreen> createState() => _WordListScreenState();
}

class _WordListScreenState extends State<WordListScreen> {
  Future<UnitLexicon>? _future;
  _Cover _cover = _Cover.none;
  int? _group;
  final _peek = <int>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.lexicon(widget.unitId);
  }

  void _reload() {
    final next = AppScope.of(context).api.lexicon(widget.unitId);
    setState(() {
      _future = next;
    });
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('词表')),
      body: FutureBuilder<UnitLexicon>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorRetry(error: snap.error!, onRetry: _reload);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          return _body(snap.data!);
        },
      ),
    );
  }

  Widget _body(UnitLexicon lex) {
    final unlocked = lex.words.where((w) => w.unlocked).toList();
    final groups = unlocked.map((w) => w.groupIndex).toSet().toList()..sort();
    final visible = _group == null ? unlocked : unlocked.where((w) => w.groupIndex == _group).toList();
    final locked = lex.words.where((w) => !w.unlocked).map((w) => w.groupIndex).toSet().toList()..sort();
    final words = visible.map((w) => w.word).toList();
    final learned = visible.where((w) => w.learned).length;
    final fresh = visible.where((w) => w.learnedToday).length;
    final due = visible.where((w) => w.due).length;
    return PageBody(
      child: ListView(children: [
        Text('今日新学 $fresh · 待复习 $due · 已学 $learned/${visible.length}', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        SegmentedButton<_Cover>(
          segments: const [
            ButtonSegment(value: _Cover.none, label: Text('无遮盖')),
            ButtonSegment(value: _Cover.zh, label: Text('遮中文')),
            ButtonSegment(value: _Cover.en, label: Text('遮英文')),
          ],
          selected: {_cover},
          onSelectionChanged: (s) {
            if (s.isEmpty) return;
            setState(() {
              _cover = s.first;
              _peek.clear();
            });
          },
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(label: const Text('全部'), selected: _group == null, onSelected: (_) => setState(() => _group = null)),
          for (final g in groups)
            ChoiceChip(
              label: Text('第 ${g + 1} 组'),
              selected: _group == g,
              onSelected: (_) => setState(() => _group = g),
            ),
        ]),
        const SizedBox(height: 12),
        Text(_group == null ? '练习范围：已解锁的全部词' : '练习范围：第 ${_group! + 1} 组',
            style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _practiceButton('看英选义', words.isEmpty ? null : () => _open(DrillScreen(
                unitId: widget.unitId, groupIndex: _group, words: words, mode: 'en2cn'))),
          _practiceButton('看义选英', words.isEmpty ? null : () => _open(DrillScreen(
                unitId: widget.unitId, groupIndex: _group, words: words, mode: 'cn2en'))),
          _practiceButton('连连看', words.length < 2 ? null : () => _open(LinkScreen(
                unitId: widget.unitId, groupIndex: _group, words: words)),
              disabledHint: '至少需要 2 个词'),
          _practiceButton('纸笔听写', words.isEmpty ? null : () => _open(DictationScreen(
                unitId: widget.unitId, groupIndex: _group, words: words))),
          _practiceButton('拼写', words.isEmpty ? null : () => _open(DrillScreen(
                unitId: widget.unitId, groupIndex: _group, words: words, mode: 'spell'))),
        ]),
        const SizedBox(height: 8),
        if (visible.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('没有可练习的词')))
        else
          for (final item in visible) _card(item),
        for (final g in locked)
          ListTile(
            leading: const Icon(Icons.lock),
            title: Text('第 ${g + 1} 组'),
            subtitle: const Text('完成上一组后解锁'),
          ),
      ]),
    );
  }

  Widget _practiceButton(String label, VoidCallback? onPressed, {String? disabledHint}) {
    final button = FilledButton.tonal(onPressed: onPressed, child: Text(label));
    if (onPressed != null || disabledHint == null) return button;
    return Tooltip(message: disabledHint, child: button);
  }

  Widget _card(LexiconWord item) {
    final w = item.word;
    final hideEn = _cover == _Cover.en && !_peek.contains(w.id);
    final hideZh = _cover == _Cover.zh && !_peek.contains(w.id);
    final text = Theme.of(context).textTheme;
    return Card(
      child: InkWell(
        onTap: _cover == _Cover.none
            ? null
            : () => setState(() {
                  if (_peek.contains(w.id)) {
                    _peek.remove(w.id);
                  } else {
                    _peek.add(w.id);
                  }
                }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(hideEn ? '点击显示' : w.headword, style: text.titleLarge),
                if (!hideEn && w.phonetic != null) Text(w.phonetic!),
                const SizedBox(height: 4),
                Text(hideZh ? '点击显示' : w.meaning),
                if (item.learnedToday || item.due)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(item.learnedToday ? '新学' : '复习',
                        style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                  ),
              ]),
            ),
            if (!hideEn) SpeakButton(text: w.headword, size: 24),
          ]),
        ),
      ),
    );
  }
}
