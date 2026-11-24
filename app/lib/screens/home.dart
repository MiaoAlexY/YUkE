import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../widgets.dart';
import 'login.dart';
import 'review.dart';
import 'unit.dart';
import 'wrongbook.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Future<(Me, List<Textbook>)>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<(Me, List<Textbook>)> _load() async {
    final scope = AppScope.of(context);
    final me = await scope.api.me();
    await scope.speech.setAccent(me.accent);
    return (me, await scope.api.textbooks());
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _reload();
  }

  void _toLogin() => Navigator.of(context)
      .pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => const LoginScreen()), (_) => false);

  Future<void> _settings(Me me) async {
    final scope = AppScope.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.record_voice_over),
            title: Text('发音：${me.accent == Accent.us ? '美音' : '英音'}'),
            subtitle: Text('切换为${me.accent == Accent.us ? '英音' : '美音'}'),
            onTap: () => Navigator.pop(ctx, 'accent'),
          ),
          ListTile(leading: const Icon(Icons.logout), title: const Text('退出登录'), onTap: () => Navigator.pop(ctx, 'logout')),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text('注销账号并删除全部学习数据', style: TextStyle(color: Colors.red)),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ]),
      ),
    );
    if (!mounted || action == null) return;
    try {
      switch (action) {
        case 'accent':
          final next = me.accent == Accent.us ? Accent.uk : Accent.us;
          await scope.api.setAccent(next);
          await scope.speech.setAccent(next);
          _reload();
        case 'logout':
          await scope.api.logout();
          _toLogin();
        case 'delete':
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('确认注销？'),
              content: const Text('注销后学习记录、错题和打卡全部删除，无法恢复。'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
                TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('注销')),
              ],
            ),
          );
          if (ok == true) {
            await scope.api.deleteAccount();
            _toLogin();
          }
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(Me, List<Textbook>)>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          final err = snap.error;
          if (err is ApiException && err.statusCode == 401) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _toLogin());
          }
          return Scaffold(body: ErrorRetry(error: err!, onRetry: _reload));
        }
        if (!snap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final (me, books) = snap.data!;
        final stats = _Stats(me: me, onReview: () => _open(const ReviewScreen()), onWrong: () => _open(const WrongBookScreen()));
        final units = _UnitList(books: books, onOpen: (u) => _open(UnitScreen(unitId: u.id, title: u.title)));
        return Scaffold(
          appBar: AppBar(
            title: Text('你好，${me.nickname}'),
            actions: [IconButton(icon: const Icon(Icons.settings), tooltip: '设置', onPressed: () => _settings(me))],
          ),
          body: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: PageBody(
              maxWidth: 1100,
              child: isTablet(context) && MediaQuery.sizeOf(context).width > 840
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 340, child: ListView(children: [stats])),
                      const SizedBox(width: 24),
                      Expanded(child: units),
                    ])
                  : ListView(children: [stats, const SizedBox(height: 16), units]),
            ),
          ),
        );
      },
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.me, required this.onReview, required this.onWrong});
  final Me me;
  final VoidCallback onReview, onWrong;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            Icon(me.checkedInToday ? Icons.local_fire_department : Icons.local_fire_department_outlined,
                size: 48, color: me.checkedInToday ? Colors.orange : Colors.grey),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('连续打卡 ${me.streak} 天', style: text.titleLarge),
                Text(me.checkedInToday ? '今天已打卡' : '学完一组单词即可打卡', style: text.bodyMedium),
                Text('已学 ${me.learnedWords} 个词', style: text.bodyMedium),
              ]),
            ),
          ]),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.replay),
          title: const Text('今日复习'),
          subtitle: Text(me.dueReviews > 0 ? '${me.dueReviews} 个词待复习' : '暂无到期的词'),
          trailing: const Icon(Icons.chevron_right),
          enabled: me.dueReviews > 0,
          onTap: onReview,
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.menu_book),
          title: const Text('错题本'),
          subtitle: Text(me.wrongQuestions > 0 ? '${me.wrongQuestions} 道错题' : '暂无错题'),
          trailing: const Icon(Icons.chevron_right),
          enabled: me.wrongQuestions > 0,
          onTap: onWrong,
        ),
      ),
    ]);
  }
}

class _UnitList extends StatelessWidget {
  const _UnitList({required this.books, required this.onOpen});
  final List<Textbook> books;
  final ValueChanged<UnitSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    if (books.isEmpty) return const Center(child: Text('还没有词书，请联系老师导入内容'));
    final text = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final b in books) ...[
        Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(b.name, style: text.titleMedium)),
        for (final u in b.units)
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              title: Text(u.title, style: text.titleMedium),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${u.wordCount} 个词 · ${u.groupCount} 组 · 已完成 ${u.completedGroups} 组'),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: u.groupCount == 0 ? 0 : u.completedGroups / u.groupCount),
                ]),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => onOpen(u),
            ),
          ),
      ],
    ]);
  }
}
