import 'package:material_ui/material_ui.dart';

import '../models.dart';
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
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.task_alt, size: 80, color: Colors.green),
                const SizedBox(height: 12),
                Text(words.isEmpty ? '今天没有要复习的词' : '复习完成！答对 $_correct/${words.length}',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 24),
                FilledButton(onPressed: () => Navigator.pop(context), child: const Text('返回')),
              ]),
            );
          }
          final w = words[_pos];
          return Column(children: [
            LinearProgressIndicator(value: (_pos + 1) / words.length, minHeight: 6),
            Padding(padding: const EdgeInsets.all(8), child: Text('${_pos + 1}/${words.length}')),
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
