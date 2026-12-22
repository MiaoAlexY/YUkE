import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'highlight.dart';
import 'match.dart';
import 'passage.dart';
import 'quote.dart';
import 'short_sentence.dart';
import 'study.dart';
import 'wordlist.dart';

/// 单元分组列表：单元内按顺序解锁，已完成的组可回看
class UnitScreen extends StatefulWidget {
  const UnitScreen({super.key, required this.unitId, required this.title});
  final int unitId;
  final String title;

  @override
  State<UnitScreen> createState() => _UnitScreenState();
}

class _UnitScreenState extends State<UnitScreen> {
  Future<UnitGroups>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.groups(widget.unitId);
  }

  void _reload() {
    final next = AppScope.of(context).api.groups(widget.unitId);
    setState(() {
      _future = next;
    });
  }

  Future<void> _study(GroupInfo g) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => StudyScreen(unitId: widget.unitId, index: g.index),
    ));
    if (mounted) _reload();
  }

  Future<void> _highlight(GroupInfo g) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => HighlightScreen(unitId: widget.unitId, index: g.index, title: widget.title),
    ));
  }

  Future<void> _match(GroupInfo g) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MatchScreen(unitId: widget.unitId, index: g.index),
    ));
    if (mounted) _reload();
  }

  Future<void> _quotes() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => QuoteScreen(unitId: widget.unitId, title: widget.title),
    ));
  }

  Future<void> _shorts() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ShortSentenceScreen(unitId: widget.unitId, title: widget.title),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: TextButton.icon(
              style: TextButton.styleFrom(
                backgroundColor: AppColors.surface,
                side: const BorderSide(color: AppColors.border),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PassageScreen(unitId: widget.unitId, title: widget.title),
              )),
              icon: const Icon(Icons.article_outlined, size: 18),
              label: const Text('课文'),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 12, 8),
            child: TextButton.icon(
              style: TextButton.styleFrom(
                backgroundColor: AppColors.brandSoft,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => WordListScreen(unitId: widget.unitId),
              )),
              icon: const Icon(Icons.view_list_rounded, size: 18),
              label: const Text('词表'),
            ),
          ),
        ],
      ),
      body: FutureBuilder<UnitGroups>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorRetry(error: snap.error!, onRetry: _reload);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final groups = snap.data!.groups;
          final today = groups.where((g) => !g.completed && g.unlocked).firstOrNull;
          final text = Theme.of(context).textTheme;
          return PageBody(
            child: ListView(children: [
              if (today != null)
                SurfaceCard(
                  padding: const EdgeInsets.all(22),
                  borderColor: null,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.brand, AppColors.brandDark],
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.bolt_rounded, size: 15, color: Color(0xFFFFD166)),
                          SizedBox(width: 4),
                          Text('正在学习', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    Text(
                      '今日任务：第 ${today.index + 1} 组 · ${today.size} 个词',
                      style: text.headlineSmall?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final w in today.preview)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(w, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w500)),
                          ),
                      ],
                    ),
                    if (today.inProgress) ...[
                      const SizedBox(height: 16),
                      RoundedProgressBar(
                        value: today.percent! / 100,
                        height: 8,
                        color: const Color(0xFFFFD166),
                        trackColor: Colors.white.withValues(alpha: 0.22),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '已学 ${today.percent}%',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.brandDark,
                      ),
                      onPressed: () => _study(today),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(today.inProgress ? '继续学习' : '开始学习'),
                    ),
                  ]),
                )
              else
                SurfaceCard(
                  padding: const EdgeInsets.all(20),
                  color: AppColors.successSoft,
                  borderColor: AppColors.successBorder,
                  shadow: false,
                  child: Row(children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: const Icon(Icons.celebration_rounded, color: AppColors.amber, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        '本单元所有分组都学完了！',
                        style: text.titleMedium?.copyWith(color: AppColors.success),
                      ),
                    ),
                  ]),
                ),
              const SizedBox(height: 16),
              SurfaceCard(
                padding: const EdgeInsets.all(16),
                onTap: _shorts,
                child: Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: AppColors.brandSoft, borderRadius: BorderRadius.circular(13)),
                    child: const Icon(Icons.short_text_rounded, color: AppColors.brandDark),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('课本短句练习', style: text.titleMedium),
                      const SizedBox(height: 4),
                      Text('听写、中译英、挖空', style: text.bodySmall),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.inkMuted),
                ]),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                child: Row(children: [
                  Container(
                    width: 4,
                    height: 16,
                    decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(99)),
                  ),
                  const SizedBox(width: 8),
                  Text('单元分组（共 ${groups.length} 组）', style: text.titleMedium),
                ]),
              ),
              for (final g in groups) ...[
                _GroupCard(
                  group: g,
                  isCurrent: today != null && g.index == today.index,
                  onStudy: g.unlocked ? () => _study(g) : null,
                  onHighlight: g.completed ? () => _highlight(g) : null,
                  onMatch: g.completed ? () => _match(g) : null,
                  onQuotes: g.completed ? _quotes : null,
                ),
                const SizedBox(height: 10),
              ],
            ]),
          );
        },
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.isCurrent,
    required this.onStudy,
    required this.onHighlight,
    required this.onMatch,
    required this.onQuotes,
  });

  final GroupInfo group;
  final bool isCurrent;
  final VoidCallback? onStudy;
  final VoidCallback? onHighlight;
  final VoidCallback? onMatch;
  final VoidCallback? onQuotes;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final text = Theme.of(context).textTheme;
    final statusText = g.inProgress
        ? '学到 ${g.percent}%'
        : g.completed
            ? '已完成，点此再学一遍'
            : g.unlocked
                ? '去学习'
                : '完成上一组后解锁';

    return Opacity(
      opacity: g.unlocked ? 1 : 0.62,
      child: SurfaceCard(
        padding: const EdgeInsets.all(16),
        borderColor: isCurrent ? AppColors.brand : AppColors.border,
        shadow: g.unlocked,
        onTap: onStudy,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: g.completed
                    ? AppColors.successSoft
                    : g.unlocked
                        ? AppColors.brandSoft
                        : AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Center(
                child: g.completed
                    ? const Icon(Icons.check_rounded, color: AppColors.success)
                    : g.unlocked
                        ? Text(
                            '${g.index + 1}',
                            style: const TextStyle(color: AppColors.brandDark, fontWeight: FontWeight.w700, fontSize: 17),
                          )
                        : const Icon(Icons.lock_outline_rounded, color: AppColors.inkMuted, size: 20),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('第 ${g.index + 1} 组 · ${g.size} 个词', style: text.titleMedium)),
                  if (g.inProgress)
                    StatusPill(label: '${g.percent}%', background: AppColors.amberSoft, foreground: AppColors.amberInk)
                  else if (g.completed)
                    const StatusPill(label: '已完成', background: AppColors.successSoft, foreground: AppColors.success),
                ]),
                const SizedBox(height: 4),
                Text(
                  g.preview.join(' · '),
                  style: text.bodyMedium?.copyWith(color: AppColors.inkSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(statusText, style: text.bodySmall),
              ]),
            ),
            if (g.unlocked && !g.completed)
              const Icon(Icons.chevron_right_rounded, color: AppColors.brand),
          ]),
          if (g.completed) ...[
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  onPressed: onHighlight,
                  icon: const Icon(Icons.highlight_rounded, size: 18, color: AppColors.brand),
                  label: const Text('课文高亮'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    backgroundColor: g.matchCompleted ? AppColors.surfaceMuted : AppColors.amberSoft,
                    foregroundColor: g.matchCompleted ? AppColors.ink : AppColors.amberInk,
                    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  onPressed: onMatch,
                  icon: Icon(g.matchCompleted ? Icons.replay_rounded : Icons.grid_view_rounded, size: 18),
                  label: Text(g.matchCompleted ? '再玩' : '消消乐'),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(42),
                textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              onPressed: onQuotes,
              icon: const Icon(Icons.emoji_events_rounded, size: 18, color: AppColors.brand),
              label: const Text('金句闯关'),
            ),
          ],
        ]),
      ),
    );
  }
}
