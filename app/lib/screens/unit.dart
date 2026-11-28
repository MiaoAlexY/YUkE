import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../widgets.dart';
import 'highlight.dart';
import 'match.dart';
import 'passage.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => PassageScreen(unitId: widget.unitId, title: widget.title),
          )), child: const Text('课文')),
          TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => WordListScreen(unitId: widget.unitId),
          )), child: const Text('词表')),
        ],
      ),
      body: FutureBuilder<UnitGroups>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorRetry(error: snap.error!, onRetry: _reload);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final groups = snap.data!.groups;
          final today = groups.where((g) => !g.completed && g.unlocked).firstOrNull;
          return PageBody(
            child: ListView(children: [
              if (today != null)
                Card(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('今日任务：第 ${today.index + 1} 组 · ${today.size} 个词',
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text(today.preview.join(' · ')),
                      if (today.inProgress) ...[
                        const SizedBox(height: 12),
                        LinearProgressIndicator(value: today.percent! / 100),
                        const SizedBox(height: 4),
                        Text('已学 ${today.percent}%'),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                          onPressed: () => _study(today), child: Text(today.inProgress ? '继续学习' : '开始学习')),
                    ]),
                  ),
                )
              else
                const Card(child: ListTile(leading: Icon(Icons.celebration), title: Text('本单元所有分组都学完了！'))),
              const SizedBox(height: 12),
              for (final g in groups)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: g.completed ? const Icon(Icons.check) : g.unlocked ? Text('${g.index + 1}') : const Icon(Icons.lock),
                    ),
                    title: Text('第 ${g.index + 1} 组 · ${g.size} 个词'),
                    subtitle: Text(
                      '${g.preview.join(' · ')}\n${g.inProgress ? '学到 ${g.percent}%' : g.completed ? '已完成，点此再学一遍' : g.unlocked ? '去学习' : '完成上一组后解锁'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: g.completed
                        ? Column(mainAxisSize: MainAxisSize.min, children: [
                            TextButton(onPressed: () => _highlight(g), child: const Text('课文高亮')),
                            TextButton(
                              onPressed: () => _match(g),
                              child: Text(g.matchCompleted ? '再玩' : '消消乐'),
                            ),
                          ])
                        : null,
                    enabled: g.unlocked,
                    onTap: g.unlocked ? () => _study(g) : null,
                  ),
                ),
            ]),
          );
        },
      ),
    );
  }
}
