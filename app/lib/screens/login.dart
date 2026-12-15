import 'package:material_ui/material_ui.dart';

import '../theme.dart';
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

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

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
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE4F4F2), AppColors.canvas, AppColors.canvas],
            stops: [0.0, 0.42, 1.0],
          ),
        ),
        child: PageBody(
          maxWidth: 460,
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BrandLogo(size: 76)),
                  const SizedBox(height: 18),
                  Text('课屿', style: text.displayMedium, textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  Text('初中英语单词学习 · 试用版', style: text.titleMedium?.copyWith(color: AppColors.inkSecondary), textAlign: TextAlign.center),
                  const SizedBox(height: 28),
                  SurfaceCard(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _name,
                          maxLength: 20,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            labelText: '给自己起个昵称',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                            counterStyle: TextStyle(color: AppColors.inkMuted),
                          ),
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => canStart ? _start() : null,
                        ),
                        const SizedBox(height: 8),
                        Material(
                          color: AppColors.canvas,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: _agreed ? AppColors.brandBorder : AppColors.border),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: CheckboxListTile(
                            value: _agreed,
                            onChanged: (v) => setState(() => _agreed = v ?? false),
                            controlAffinity: ListTileControlAffinity.leading,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            title: Text(
                              '我已和家长一起阅读试用说明：本试用只保存昵称和学习记录，可随时在设置里注销并删除全部数据。',
                              style: text.bodySmall?.copyWith(color: AppColors.inkSecondary, fontSize: 13),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: canStart ? _start : null,
                          child: Text(_busy ? '请稍候…' : '开始学习'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      StatusPill(label: '音节拆分', icon: Icons.auto_awesome_rounded),
                      StatusPill(label: '听读跟练', icon: Icons.graphic_eq_rounded),
                      StatusPill(label: '抗遗忘复习', icon: Icons.replay_rounded),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
