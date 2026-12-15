// 消消乐：学完一组后解锁。只用本组词，英文和中文配对消除。
// 每局最多 6 对，多出来的词分到下一局，对数不随点错减少。

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../practice_rules.dart';
import '../theme.dart';
import '../widgets.dart';

class _Card {
  _Card(this.wordId, this.label, this.english, this.speak);
  final int wordId;
  final String label;
  final bool english;
  final String speak;
}

class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key, required this.unitId, required this.index});
  final int unitId;
  final int index;

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  Future<List<Word>>? _future;
  List<Word> _words = const [];
  List<int> _boards = const [];
  int _board = 0;
  List<_Card> _cards = const [];
  final _gone = <int>{};
  int? _selected;
  int _shakeGen = 0;
  Set<int> _shaking = const {};
  int _wrong = 0;
  bool _finishing = false;
  bool _done = false;
  bool _saveFailed = false;
  final _watch = Stopwatch();
  final _confetti = GlobalKey<ConfettiState>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<List<Word>> _load() async {
    final g = await AppScope.of(context).api.group(widget.unitId, widget.index);
    _words = g.words;
    _boards = matchBoards(_words.length);
    _watch.start();
    if (_boards.isNotEmpty) _deal();
    return _words;
  }

  void _deal() {
    final start = _boards.take(_board).fold<int>(0, (a, b) => a + b);
    final slice = _words.sublist(start, start + _boards[_board]);
    _cards = [
      for (final w in slice) ...[
        _Card(w.id, w.headword, true, w.headword),
        _Card(w.id, w.meaning, false, w.headword),
      ],
    ]..shuffle();
    _gone.clear();
    _selected = null;
    _shaking = const {};
  }

  void _tap(int i) {
    if (_done || _finishing || _gone.contains(i)) return;
    final sel = _selected;
    if (sel == null) {
      setState(() => _selected = i);
      return;
    }
    if (sel == i) {
      setState(() => _selected = null);
      return;
    }
    final a = _cards[sel];
    final b = _cards[i];
    if (a.wordId == b.wordId && a.english != b.english) {
      setState(() {
        _gone.add(sel);
        _gone.add(i);
        _selected = null;
      });
      AppScope.of(context).speech.speak(a.speak);
      _confetti.currentState?.burst();
      if (_gone.length == _cards.length) _advance();
    } else {
      setState(() {
        _wrong++;
        _shakeGen++;
        _shaking = {sel, i};
        _selected = null;
      });
    }
  }

  void _advance() {
    if (_board + 1 < _boards.length) {
      setState(() {
        _board++;
        _deal();
      });
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    if (_finishing || _done) return;
    setState(() { _finishing = true; _saveFailed = false; });
    try {
      await AppScope.of(context).api.submitPractice(
            unitId: widget.unitId, groupIndex: widget.index, mode: 'match', correct: _words.length,
            total: _words.length, wrong: _wrong, durationMs: _watch.elapsedMilliseconds, cleared: true,
          );
      if (!mounted) return;
      setState(() { _finishing = false; _done = true; });
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
      setState(() { _finishing = false; _saveFailed = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('第 ${widget.index + 1} 组 · 消消乐')),
      body: FutureBuilder<List<Word>>(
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
          if (_words.isEmpty) return const Center(child: Text('本组没有单词'));
          if (_saveFailed && !_done) {
            return CelebrationHero(
              icon: Icons.cloud_off_rounded,
              iconColor: AppColors.danger,
              haloColor: AppColors.dangerSoft,
              title: '结果没有保存',
              subtitleWidgets: const [
                Text('网络没有连上，这一次还不算完成。', textAlign: TextAlign.center),
              ],
              actions: [
                FilledButton(onPressed: _finishing ? null : _finish, child: const Text('重新提交')),
              ],
            );
          }
          return Confetti(key: _confetti, child: _done ? _summary() : _boardView());
        },
      ),
    );
  }

  Widget _summary() {
    final text = Theme.of(context).textTheme;
    return CelebrationHero(
      icon: Icons.celebration_rounded,
      iconColor: AppColors.amber,
      haloColor: AppColors.amberSoft,
      title: '本组消消乐完成',
      subtitleWidgets: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.canvas,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(children: [
            Text('消除 ${_words.length} 个词', style: text.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text('点错 $_wrong 次', style: text.bodyMedium, textAlign: TextAlign.center),
          ]),
        ),
      ],
      actions: [
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('返回')),
      ],
    );
  }

  Widget _boardView() {
    final cols = isTablet(context) ? 4 : 3;
    return PageBody(
      maxWidth: 880,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(children: [
        SurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shadow: false,
          child: Row(children: [
            Expanded(
              child: Text(
                '第 ${_board + 1}/${_boards.length} 局 · 点英文和对应的中文',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (_wrong > 0)
              StatusPill(
                label: '错 $_wrong',
                background: AppColors.dangerSoft,
                foreground: AppColors.danger,
              ),
          ]),
        ),
        if (_finishing) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(),
        ],
        const SizedBox(height: 14),
        Expanded(
          child: GridView.count(
            crossAxisCount: cols,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: isTablet(context) ? 1.6 : 1.35,
            children: [
              for (var i = 0; i < _cards.length; i++)
                _gone.contains(i)
                    ? const SizedBox.shrink()
                    : _MatchCard(
                        key: ValueKey('$_board-$i'),
                        label: _cards[i].label,
                        english: _cards[i].english,
                        selected: _selected == i,
                        shakeGen: _shaking.contains(i) ? _shakeGen : 0,
                        onTap: () => _tap(i),
                      ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _MatchCard extends StatefulWidget {
  const _MatchCard({
    super.key,
    required this.label,
    required this.english,
    required this.selected,
    required this.shakeGen,
    required this.onTap,
  });
  final String label;
  final bool english;
  final bool selected;
  final int shakeGen;
  final VoidCallback onTap;

  @override
  State<_MatchCard> createState() => _MatchCardState();
}

class _MatchCardState extends State<_MatchCard> with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));

  @override
  void didUpdateWidget(_MatchCard old) {
    super.didUpdateWidget(old);
    if (widget.shakeGen != old.shakeGen && widget.shakeGen > 0) _shake.forward(from: 0);
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.selected
        ? AppColors.brand
        : widget.english
            ? AppColors.surface
            : const Color(0xFFF9FBFA);
    final border = widget.selected
        ? AppColors.brandDark
        : widget.english
            ? AppColors.brandBorder
            : AppColors.border;
    final fg = widget.selected ? Colors.white : AppColors.ink;

    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) {
        final dx = sin(_shake.value * pi * 4) * 8 * (1 - _shake.value);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: widget.selected ? 2 : 1.2),
          boxShadow: widget.selected ? const [AppColors.brandGlow] : const [AppColors.cardShadow],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: widget.onTap,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: fg, height: 1.3),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
