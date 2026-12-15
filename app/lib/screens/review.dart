import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'exercises.dart';

/// 今日复习：到期的词逐个做「选」，结果按艾宾浩斯间隔排下一次复习
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  Future<List<Word>>? _future;
  int _pos = 0;
  int _correct = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.reviewToday();
  }

  Future<void> _answer(Word w, bool correct) async {
    try {
      await AppScope.of(context).api.submitReview(w.id, correct);
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    if (!mounted) return;
    setState(() {
      if (correct) _correct++;
      _pos++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('今日复习')),
      body: FutureBuilder<List<Word>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetry(error: snap.error!, onRetry: () {
              final next = AppScope.of(context).api.reviewToday();
              setState(() {
                _future = next;
              });
            });
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final words = snap.data!;
          if (_pos >= words.length) {
            return CelebrationHero(
              icon: Icons.task_alt_rounded,
              iconColor: AppColors.success,
              haloColor: AppColors.successSoft,
              title: words.isEmpty ? '今天没有要复习的词' : '复习完成！答对 $_correct/${words.length}',
              actions: [
                FilledButton(onPressed: () => Navigator.pop(context), child: const Text('返回')),
              ],
            );
          }
          final w = words[_pos];
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Row(children: [
                    Expanded(child: RoundedProgressBar(value: (_pos + 1) / words.length, height: 8)),
                    const SizedBox(width: 12),
                    StatusPill(label: '${_pos + 1}/${words.length}'),
                  ]),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: PageBody(child: ChooseStep(key: ValueKey(w.id), word: w, onDone: (ok) => _answer(w, ok))),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
