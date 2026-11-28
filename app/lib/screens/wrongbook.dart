import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../widgets.dart';
import 'exercises.dart';

/// 错题本：重做错题，答对后移出
class WrongBookScreen extends StatefulWidget {
  const WrongBookScreen({super.key});

  @override
  State<WrongBookScreen> createState() => _WrongBookScreenState();
}

class _WrongBookScreenState extends State<WrongBookScreen> {
  Future<List<WrongQuestion>>? _future;
  int _pos = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.wrongQuestions();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('错题本')),
      body: FutureBuilder<List<WrongQuestion>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetry(error: snap.error!, onRetry: () {
              final next = AppScope.of(context).api.wrongQuestions();
              setState(() {
                _future = next;
              });
            });
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final qs = snap.data!;
          if (_pos >= qs.length) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.task_alt, size: 80, color: Colors.green),
                const SizedBox(height: 12),
                Text(qs.isEmpty ? '没有错题' : '错题都过了一遍，答对的已移出错题本', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 24),
                FilledButton(onPressed: () => Navigator.pop(context), child: const Text('返回')),
              ]),
            );
          }
          final q = qs[_pos];
          return Column(children: [
            LinearProgressIndicator(value: (_pos + 1) / qs.length, minHeight: 6),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text('${_pos + 1}/${qs.length} · 单词 ${q.headword} · 错过 ${q.wrongCount} 次'),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: PageBody(
                  child: QuestionStep(key: ValueKey(q.id), question: q, onDone: (_) => setState(() => _pos++)),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
