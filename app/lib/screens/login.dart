import 'package:material_ui/material_ui.dart';

import '../widgets.dart';
import 'home.dart';

/// MVP 试用登录：只填昵称，不采集手机号等个人信息
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  bool _agreed = false;
  bool _busy = false;

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.register(_name.text.trim());
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const HomeScreen()));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final canStart = !_busy && _agreed && _name.text.trim().isNotEmpty;
    return Scaffold(
      body: PageBody(
        maxWidth: 480,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('课屿', style: text.displayMedium, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text('初中英语单词学习 · 试用版', style: text.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 40),
          TextField(
            controller: _name,
            maxLength: 20,
            decoration: const InputDecoration(labelText: '给自己起个昵称', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => canStart ? _start() : null,
          ),
          CheckboxListTile(
            value: _agreed,
            onChanged: (v) => setState(() => _agreed = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('我已和家长一起阅读试用说明：本试用只保存昵称和学习记录，可随时在设置里注销并删除全部数据。'),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: canStart ? _start : null, child: Text(_busy ? '请稍候…' : '开始学习')),
        ]),
      ),
    );
  }
}
