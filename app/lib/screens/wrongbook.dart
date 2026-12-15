import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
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
            return CelebrationHero(
              icon: Icons.task_alt_rounded,
              iconColor: AppColors.success,
              haloColor: AppColors.successSoft,
              title: qs.isEmpty ? '没有错题' : '错题都过了一遍，答对的已移出错题本',
              actions: [
                FilledButton(onPressed: () => Navigator.pop(context), child: const Text('返回')),
              ],
            );
          }
          final q = qs[_pos];
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(children: [
                    RoundedProgressBar(value: (_pos + 1) / qs.length, height: 8, color: AppColors.danger),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: StatusPill(
                        label: '${_pos + 1}/${qs.length} · 单词 ${q.headword} · 错过 ${q.wrongCount} 次',
                        background: AppColors.dangerSoft,
                        foreground: AppColors.danger,
                      ),
                    ),
                  ]),
                ),
              ),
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
