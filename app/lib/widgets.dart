// 通用组件：依赖注入、页面容器、撒花动效、助拼键盘。

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'follow_score.dart';
import 'speech.dart';
import 'voice.dart';

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.api, required this.speech, required this.voice, required super.child,
      this.scorer = const LocalEnergyScorer()});
  final Api api;
  final Speech speech;
  final Voice voice;

  /// 跟读打分。默认是本地音量估算，可换成以后的评测实现。
  final FollowScorer scorer;

  static AppScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      api != oldWidget.api || speech != oldWidget.speech || voice != oldWidget.voice || scorer != oldWidget.scorer;
}

/// 平板上限制内容宽度并居中，手机上铺满
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child, this.maxWidth = 760});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      );
}

bool isTablet(BuildContext context) => MediaQuery.sizeOf(context).shortestSide >= 600;

void showError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : '出错了：$e')));
}

/// 加载失败时显示重试
class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(error is ApiException ? (error as ApiException).message : '加载失败'),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('重试')),
        ]),
      );
}

/// 答对时的撒花动效：在子组件上叠一层彩色纸屑
class Confetti extends StatefulWidget {
  const Confetti({super.key, required this.child});
  final Widget child;

  @override
  State<Confetti> createState() => ConfettiState();
}

class ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
  List<_Piece> _pieces = const [];

  void burst() {
    final r = Random();
    const colors = [Colors.pink, Colors.amber, Colors.teal, Colors.blue, Colors.orange, Colors.purple];
    setState(() {
      _pieces = List.generate(36, (_) => _Piece(
            dx: r.nextDouble() * 2 - 1,
            speed: 0.6 + r.nextDouble() * 0.8,
            spin: r.nextDouble() * 6,
            color: colors[r.nextInt(colors.length)],
          ));
    });
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => _c.isAnimating
                  ? CustomPaint(painter: _ConfettiPainter(_pieces, _c.value))
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ]);
}

class _Piece {
  const _Piece({required this.dx, required this.speed, required this.spin, required this.color});
  final double dx, speed, spin;
  final Color color;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.t);
  final List<_Piece> pieces;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height * 0.35);
    for (final p in pieces) {
      final paint = Paint()..color = p.color.withValues(alpha: 1 - t);
      final pos = origin + Offset(p.dx * size.width * 0.45 * t, -size.height * 0.3 * p.speed * t + size.height * 0.6 * t * t);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(p.spin * t * pi);
      canvas.drawRect(const Rect.fromLTWH(-4, -7, 8, 14), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// 助拼键盘：26 个字母加退格，供「写」与拼写题使用，可切换回系统键盘
class SpellKeyboard extends StatelessWidget {
  const SpellKeyboard({super.key, required this.onKey, required this.onBackspace});
  final ValueChanged<String> onKey;
  final VoidCallback onBackspace;

  static const _rows = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];

  @override
  Widget build(BuildContext context) {
    final keySize = isTablet(context) ? 52.0 : 34.0;
    Widget key(String label, VoidCallback onTap, {double widthFactor = 1}) => Padding(
          padding: const EdgeInsets.all(3),
          child: SizedBox(
            width: keySize * widthFactor,
            height: keySize * 1.25,
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onTap,
                child: Center(child: Text(label, style: TextStyle(fontSize: keySize * 0.45))),
              ),
            ),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (final row in _rows)
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final ch in row.split('')) key(ch, () => onKey(ch)),
          if (row == _rows.last) key('⌫', onBackspace, widthFactor: 1.6),
        ]),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        key('空格', () => onKey(' '), widthFactor: 4),
        key("'", () => onKey("'")),
        key('-', () => onKey('-')),
      ]),
    ]);
  }
}
