import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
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
  Future<(Me, List<Textbook>, StudyPlan)>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<(Me, List<Textbook>, StudyPlan)> _load() async {
    final scope = AppScope.of(context);
    final me = await scope.api.me();
    await scope.speech.setAccent(me.accent);
    final books = await scope.api.textbooks();
    final plan = await scope.api.plan();
    return (me, books, plan);
  }

  Future<void> _pickTier(StudyPlan plan) async {
    final id = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const ListTile(
              contentPadding: EdgeInsets.symmetric(horizontal: 8),
              title: Text('选择难度档', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              subtitle: Text('每日词数和跟读句数暂定，还没最终确定。'),
            ),
            const SizedBox(height: 8),
            for (final t in plan.tiers) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: plan.tier == t.id ? AppColors.brandSoft : AppColors.canvas,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: plan.tier == t.id ? AppColors.brand : AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    title: Text(
                      '${t.label} · 每天 ${t.words} 个词、${t.lines} 句跟读',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: plan.tier == t.id ? AppColors.brandDark : AppColors.ink,
                      ),
                    ),
                    trailing: plan.tier == t.id
                        ? const Icon(Icons.check_circle_rounded, color: AppColors.brand)
                        : const Icon(Icons.circle_outlined, color: AppColors.inkMuted),
                    onTap: () => Navigator.pop(ctx, t.id),
                  ),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
    if (!mounted || id == null || id == plan.tier) return;
    try {
      await AppScope.of(context).api.setPlan(id);
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _reload() {
    final next = _load();
    setState(() {
      _future = next;
    });
  }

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
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Material(
              color: AppColors.canvas,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.brandSoft,
                    foregroundColor: AppColors.brandDark,
                    child: Icon(Icons.record_voice_over_rounded, size: 20),
                  ),
                  title: Text('发音：${me.accent == Accent.us ? '美音' : '英音'}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('切换为${me.accent == Accent.us ? '英音' : '美音'}'),
                  trailing: const Icon(Icons.swap_horiz_rounded, color: AppColors.brand),
                  onTap: () => Navigator.pop(ctx, 'accent'),
                ),
                const Divider(),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.surfaceMuted,
                    foregroundColor: AppColors.inkSecondary,
                    child: Icon(Icons.logout_rounded, size: 20),
                  ),
                  title: const Text('退出登录', style: TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () => Navigator.pop(ctx, 'logout'),
                ),
                const Divider(),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.dangerSoft,
                    foregroundColor: AppColors.danger,
                    child: Icon(Icons.delete_forever_rounded, size: 20),
                  ),
                  title: const Text('注销账号并删除全部学习数据', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
                  onTap: () => Navigator.pop(ctx, 'delete'),
                ),
              ]),
            ),
          ]),
        ),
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
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('注销'),
                ),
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
    return FutureBuilder<(Me, List<Textbook>, StudyPlan)>(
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
        final (me, books, plan) = snap.data!;
        final stats = _Stats(
          me: me,
          plan: plan,
          onReview: () => _open(const ReviewScreen()),
          onWrong: () => _open(const WrongBookScreen()),
          onTier: () => _pickTier(plan),
        );
        final units = _UnitList(books: books, onOpen: (u) => _open(UnitScreen(unitId: u.id, title: u.title)));
        final wide = isTablet(context) && MediaQuery.sizeOf(context).width > 840;
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 16,
            title: Row(children: [
              const BrandLogo(size: 36),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('你好，${me.nickname}', overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ]),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: StatusPill(
                  label: me.accent == Accent.us ? '美音' : '英音',
                  icon: Icons.volume_up_rounded,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.settings_outlined),
                tooltip: '设置',
                onPressed: () => _settings(me),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: PageBody(
              maxWidth: 1120,
              child: wide
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 372, child: ListView(children: [stats])),
                      const SizedBox(width: 24),
                      Expanded(child: ListView(children: [units])),
                    ])
                  : ListView(children: [stats, const SizedBox(height: 20), units]),
            ),
          ),
        );
      },
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.me, required this.plan, required this.onReview, required this.onWrong, required this.onTier});
  final Me me;
  final StudyPlan plan;
  final VoidCallback onReview, onWrong, onTier;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final wordRatio = plan.wordsTarget == 0 ? 0.0 : (plan.wordsLearned / plan.wordsTarget).clamp(0.0, 1.0);
    final lineRatio = plan.linesTarget == 0 ? 0.0 : (plan.linesFollowed / plan.linesTarget).clamp(0.0, 1.0);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // 打卡与学习概览英雄卡片
      SurfaceCard(
        padding: const EdgeInsets.all(22),
        borderColor: null,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.brand, AppColors.brandDark],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  me.checkedInToday ? Icons.local_fire_department_rounded : Icons.local_fire_department_outlined,
                  size: 32,
                  color: me.checkedInToday ? const Color(0xFFFFD166) : Colors.white.withValues(alpha: 0.9),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    '连续打卡 ${me.streak} 天',
                    style: text.headlineSmall?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    me.checkedInToday ? '今天已打卡' : '学完一组单词即可打卡',
                    style: text.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.88)),
                  ),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_stories_rounded, size: 18, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    '已学 ${me.learnedWords} 个词',
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: me.checkedInToday ? const Color(0xFFFFD166) : Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      me.checkedInToday ? '今日已达成' : '待打卡',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: me.checkedInToday ? const Color(0xFF5C3700) : Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),

      // 今日学习计划卡片
      SurfaceCard(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('今日计划 · ${plan.label}', style: text.titleLarge)),
            TextButton.icon(
              onPressed: onTier,
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('调整难度'),
              style: TextButton.styleFrom(
                backgroundColor: AppColors.brandSoft,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: _GoalMetric(
                label: '单词 ${plan.wordsLearned}/${plan.wordsTarget}',
                ratio: wordRatio,
                color: AppColors.brand,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _GoalMetric(
                label: '跟读 ${plan.linesFollowed}/${plan.linesTarget}',
                ratio: lineRatio,
                color: AppColors.ai,
              ),
            ),
          ]),
          if (plan.dueReviews > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.amberSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                const Icon(Icons.schedule_rounded, size: 16, color: AppColors.amberInk),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '另外有 ${plan.dueReviews} 个词到了复习时间',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.amberInk),
                  ),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 10),
          Text(plan.note, style: text.bodySmall),
        ]),
      ),
      const SizedBox(height: 14),

      // 快捷入口：今日复习 + 错题本（双列卡片）
      Row(children: [
        Expanded(
          child: _QuickActionCard(
            icon: Icons.replay_rounded,
            iconBg: me.dueReviews > 0 ? AppColors.amberSoft : AppColors.surfaceMuted,
            iconColor: me.dueReviews > 0 ? AppColors.amberInk : AppColors.inkMuted,
            title: '今日复习',
            subtitle: me.dueReviews > 0 ? '${me.dueReviews} 个词待复习' : '暂无到期的词',
            count: me.dueReviews,
            badgeColor: AppColors.amber,
            enabled: me.dueReviews > 0,
            onTap: onReview,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _QuickActionCard(
            icon: Icons.menu_book_rounded,
            iconBg: me.wrongQuestions > 0 ? AppColors.dangerSoft : AppColors.surfaceMuted,
            iconColor: me.wrongQuestions > 0 ? AppColors.danger : AppColors.inkMuted,
            title: '错题本',
            subtitle: me.wrongQuestions > 0 ? '${me.wrongQuestions} 道错题' : '暂无错题',
            count: me.wrongQuestions,
            badgeColor: AppColors.danger,
            enabled: me.wrongQuestions > 0,
            onTap: onWrong,
          ),
        ),
      ]),
    ]);
  }
}

class _GoalMetric extends StatelessWidget {
  const _GoalMetric({required this.label, required this.ratio, required this.color});
  final String label;
  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.ink)),
          const SizedBox(height: 8),
          RoundedProgressBar(value: ratio, height: 7, color: color),
        ]),
      );
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.count,
    required this.badgeColor,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg, iconColor, badgeColor;
  final String title, subtitle;
  final int count;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: enabled ? 1 : 0.65,
        child: SurfaceCard(
          padding: const EdgeInsets.all(16),
          onTap: enabled ? onTap : null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const Spacer(),
              if (count > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: badgeColor, borderRadius: BorderRadius.circular(99)),
                  child: Text('$count', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                )
              else
                const Icon(Icons.chevron_right_rounded, color: AppColors.inkMuted, size: 20),
            ]),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 2),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      );
}

class _UnitList extends StatelessWidget {
  const _UnitList({required this.books, required this.onOpen});
  final List<Textbook> books;
  final ValueChanged<UnitSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    if (books.isEmpty) {
      return const SurfaceCard(
        padding: EdgeInsets.all(32),
        child: Column(children: [
          Icon(Icons.library_books_outlined, size: 48, color: AppColors.inkMuted),
          SizedBox(height: 12),
          Text('还没有词书，请联系老师导入内容', textAlign: TextAlign.center),
        ]),
      );
    }
    final text = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final b in books) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
          child: Row(children: [
            Container(
              width: 4,
              height: 18,
              decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(99)),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(b.name, style: text.titleLarge)),
          ]),
        ),
        for (final u in b.units) ...[
          _UnitCard(unit: u, onTap: () => onOpen(u)),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 8),
      ],
    ]);
  }
}

class _UnitCard extends StatelessWidget {
  const _UnitCard({required this.unit, required this.onTap});
  final UnitSummary unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final done = unit.groupCount > 0 && unit.completedGroups >= unit.groupCount;
    final ratio = unit.groupCount == 0 ? 0.0 : unit.completedGroups / unit.groupCount;
    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      onTap: onTap,
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: done ? AppColors.successSoft : AppColors.brandSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Center(
            child: done
                ? const Icon(Icons.check_rounded, color: AppColors.success, size: 26)
                : Text(
                    'U${unit.seq}',
                    style: const TextStyle(color: AppColors.brandDark, fontWeight: FontWeight.w700, fontSize: 16),
                  ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(unit.title, style: text.titleMedium)),
              Text(
                '${(ratio * 100).round()}%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: done ? AppColors.success : AppColors.brandDark,
                ),
              ),
            ]),
            const SizedBox(height: 4),
            Text(
              '${unit.wordCount} 个词 · ${unit.groupCount} 组 · 已完成 ${unit.completedGroups} 组',
              style: text.bodySmall?.copyWith(color: AppColors.inkSecondary),
            ),
            const SizedBox(height: 10),
            RoundedProgressBar(
              value: ratio,
              height: 7,
              color: done ? AppColors.success : AppColors.brand,
            ),
          ]),
        ),
        const SizedBox(width: 10),
        const Icon(Icons.chevron_right_rounded, color: AppColors.inkMuted),
      ]),
    );
  }
}
