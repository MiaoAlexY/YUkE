// 词表：无遮盖 / 遮中文 / 遮英文，并进入专项练习。
// 只展开已解锁的组；未解锁的组显示锁，不展示释义。
// 打印 / 导出 PDF 暂定只含当前筛选下已展示的已解锁词。

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../wordlist_export.dart';
import 'exercises.dart';
import 'practice.dart';
import 'wordlist_export_screen.dart';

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
    final text = Theme.of(context).textTheme;

    return PageBody(
      child: ListView(children: [
        // 控制与专项练习面板
        SurfaceCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.insights_rounded, size: 18, color: AppColors.brand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '今日新学 $fresh · 待复习 $due · 已学 $learned/${visible.length}',
                  style: text.titleMedium,
                ),
              ),
            ]),
            const SizedBox(height: 14),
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
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 12),
            Text(
              _group == null ? '练习范围：已解锁的全部词' : '练习范围：第 ${_group! + 1} 组',
              style: text.bodySmall?.copyWith(color: AppColors.inkSecondary, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _practiceButton(
                '看英选义',
                Icons.translate_rounded,
                words.isEmpty ? null : () => _open(DrillScreen(unitId: widget.unitId, groupIndex: _group, words: words, mode: 'en2cn')),
              ),
              _practiceButton(
                '看义选英',
                Icons.abc_rounded,
                words.isEmpty ? null : () => _open(DrillScreen(unitId: widget.unitId, groupIndex: _group, words: words, mode: 'cn2en')),
              ),
              _practiceButton(
                '连连看',
                Icons.extension_rounded,
                words.length < 2 ? null : () => _open(LinkScreen(unitId: widget.unitId, groupIndex: _group, words: words)),
                disabledHint: '至少需要 2 个词',
              ),
              _practiceButton(
                '纸笔听写',
                Icons.headphones_rounded,
                words.isEmpty ? null : () => _open(DictationScreen(unitId: widget.unitId, groupIndex: _group, words: words)),
              ),
              _practiceButton(
                '拼写',
                Icons.keyboard_rounded,
                words.isEmpty ? null : () => _open(DrillScreen(unitId: widget.unitId, groupIndex: _group, words: words, mode: 'spell')),
              ),
            ]),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: _practiceButton(
                '打印 / 导出 PDF',
                Icons.print_rounded,
                visible.isEmpty
                    ? null
                    : () => _open(WordListExportScreen(
                          sheet: WordListSheet.fromLexicon(
                            unitTitle: lex.title,
                            groupIndex: _group,
                            words: lex.words,
                          ),
                        )),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        if (visible.isEmpty)
          const SurfaceCard(
            padding: EdgeInsets.symmetric(vertical: 32, horizontal: 20),
            child: Center(child: Text('没有可练习的词')),
          )
        else
          for (final item in visible) ...[
            _card(item),
            const SizedBox(height: 10),
          ],
        for (final g in locked) ...[
          Opacity(
            opacity: 0.65,
            child: SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              shadow: false,
              child: Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: AppColors.surfaceMuted, borderRadius: BorderRadius.circular(11)),
                  child: const Icon(Icons.lock_outline_rounded, color: AppColors.inkMuted, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('第 ${g + 1} 组', style: text.titleMedium),
                    Text('完成上一组后解锁', style: text.bodySmall),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ]),
    );
  }

  Widget _practiceButton(String label, IconData icon, VoidCallback? onPressed, {String? disabledHint}) {
    final button = FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        backgroundColor: AppColors.brandSoft,
        foregroundColor: AppColors.brandDark,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
    if (onPressed != null || disabledHint == null) return button;
    return Tooltip(message: disabledHint, child: button);
  }

  Widget _card(LexiconWord item) {
    final w = item.word;
    final hideEn = _cover == _Cover.en && !_peek.contains(w.id);
    final hideZh = _cover == _Cover.zh && !_peek.contains(w.id);
    final text = Theme.of(context).textTheme;
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      onTap: _cover == _Cover.none
          ? null
          : () => setState(() {
                if (_peek.contains(w.id)) {
                  _peek.remove(w.id);
                } else {
                  _peek.add(w.id);
                }
              }),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: hideEn
                    ? _MaskPill(label: '点击显示')
                    : Text(w.headword, style: text.titleLarge),
              ),
              if (item.learnedToday || item.due) ...[
                const SizedBox(width: 8),
                StatusPill(
                  label: item.learnedToday ? '新学' : '复习',
                  background: item.learnedToday ? AppColors.successSoft : AppColors.amberSoft,
                  foreground: item.learnedToday ? AppColors.success : AppColors.amberInk,
                ),
              ],
            ]),
            if (!hideEn && w.phonetic != null) ...[
              const SizedBox(height: 2),
              Text(w.phonetic!, style: text.bodySmall?.copyWith(color: AppColors.inkSecondary)),
            ],
            const SizedBox(height: 6),
            hideZh
                ? _MaskPill(label: '点击显示')
                : Text(w.meaning, style: text.bodyLarge?.copyWith(color: AppColors.inkSecondary)),
          ]),
        ),
        if (!hideEn) ...[
          const SizedBox(width: 10),
          SpeakButton(text: w.headword, size: 22),
        ],
      ]),
    );
  }
}

class _MaskPill extends StatelessWidget {
  const _MaskPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
      );
}
