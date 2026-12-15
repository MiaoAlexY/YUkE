// 通用组件：依赖注入、页面容器、卡片与徽章、品牌标志、撒花动效、助拼键盘。

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'follow_score.dart';
import 'speech.dart';
import 'theme.dart';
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
  const PageBody({super.key, required this.child, this.maxWidth = 760, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
}

bool isTablet(BuildContext context) => MediaQuery.sizeOf(context).shortestSide >= 600;

void showError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : '出错了：$e')));
}

/// 品牌图标：海岛书页剪影
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = size * 0.28;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.brandLight, AppColors.brand, AppColors.brandDark],
        ),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [AppColors.brandGlow],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: size * 0.14,
            right: size * 0.16,
            child: Container(
              width: size * 0.18,
              height: size * 0.18,
              decoration: BoxDecoration(
                color: AppColors.amber.withValues(alpha: 0.9),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Icon(Icons.menu_book_rounded, color: Colors.white, size: size * 0.52),
        ],
      ),
    );
  }
}

/// 统一质感的表面卡片
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color = AppColors.surface,
    this.borderColor = AppColors.border,
    this.gradient,
    this.radius = 20,
    this.shadow = true,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color? borderColor;
  final Gradient? gradient;
  final double radius;
  final bool shadow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(
        color: gradient == null ? color : null,
        gradient: gradient,
        borderRadius: br,
        border: borderColor == null ? null : Border.all(color: borderColor!),
        boxShadow: shadow ? const [AppColors.cardShadow] : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: br,
        clipBehavior: Clip.antiAlias,
        child: onTap != null
            ? InkWell(onTap: onTap, borderRadius: br, child: Padding(padding: padding, child: child))
            : Padding(padding: padding, child: child),
      ),
    );
  }
}

/// 精致胶囊徽章
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.icon,
    this.background = AppColors.brandSoft,
    this.foreground = AppColors.brandDark,
    this.borderColor,
  });

  final String label;
  final IconData? icon;
  final Color background;
  final Color foreground;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(99),
          border: borderColor == null ? null : Border.all(color: borderColor!),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: foreground),
              const SizedBox(width: 5),
            ],
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: foreground, height: 1.2)),
          ],
        ),
      );
}

/// 圆角进度条
class RoundedProgressBar extends StatelessWidget {
  const RoundedProgressBar({
    super.key,
    required this.value,
    this.height = 8,
    this.color = AppColors.brand,
    this.trackColor = AppColors.surfaceMuted,
  });

  final double value;
  final double height;
  final Color color;
  final Color trackColor;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(
          value: value.clamp(0.0, 1.0),
          minHeight: height,
          color: color,
          backgroundColor: trackColor,
        ),
      );
}

/// 完成结算页通用英雄区
class CelebrationHero extends StatelessWidget {
  const CelebrationHero({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.haloColor,
    required this.title,
    this.subtitleWidgets = const [],
    required this.actions,
  });

  final IconData icon;
  final Color iconColor;
  final Color haloColor;
  final String title;
  final List<Widget> subtitleWidgets;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PageBody(
      maxWidth: 480,
      child: Center(
        child: SingleChildScrollView(
          child: SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      color: haloColor,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Container(
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          color: iconColor.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 46, color: iconColor),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(title, style: text.headlineMedium, textAlign: TextAlign.center),
                if (subtitleWidgets.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ...subtitleWidgets,
                ],
                const SizedBox(height: 28),
                ...actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 加载失败时显示重试
class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: const BoxDecoration(color: AppColors.dangerSoft, shape: BoxShape.circle),
                    child: const Icon(Icons.wifi_off_rounded, size: 30, color: AppColors.danger),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    error is ApiException ? (error as ApiException).message : '加载失败',
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    label: const Text('重试'),
                  ),
                ],
              ),
            ),
          ),
        ),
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
    const colors = [
      AppColors.brand,
      AppColors.amber,
      AppColors.success,
      AppColors.ai,
      Color(0xFFEC4899),
      Color(0xFF38BDF8),
    ];
    setState(() {
      _pieces = List.generate(42, (i) => _Piece(
            dx: r.nextDouble() * 2 - 1,
            speed: 0.6 + r.nextDouble() * 0.9,
            spin: r.nextDouble() * 6,
            color: colors[r.nextInt(colors.length)],
            circle: i % 3 == 0,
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
  const _Piece({required this.dx, required this.speed, required this.spin, required this.color, required this.circle});
  final double dx, speed, spin;
  final Color color;
  final bool circle;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.t);
  final List<_Piece> pieces;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height * 0.35);
    for (final p in pieces) {
      final paint = Paint()..color = p.color.withValues(alpha: (1 - t).clamp(0.0, 1.0));
      final pos = origin + Offset(p.dx * size.width * 0.45 * t, -size.height * 0.3 * p.speed * t + size.height * 0.6 * t * t);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(p.spin * t * pi);
      if (p.circle) {
        canvas.drawCircle(Offset.zero, 4.5, paint);
      } else {
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -6.5, 8, 13), const Radius.circular(2)), paint);
      }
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
    final tablet = isTablet(context);
    final keySize = tablet ? 52.0 : 33.0;
    Widget key(String label, VoidCallback onTap, {double widthFactor = 1, bool accent = false}) => Padding(
          padding: EdgeInsets.all(tablet ? 3.5 : 2.5),
          child: Container(
            width: keySize * widthFactor,
            height: keySize * 1.28,
            decoration: BoxDecoration(
              color: accent ? AppColors.brandSoft : AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: accent ? AppColors.brandBorder : AppColors.border),
              boxShadow: const [
                BoxShadow(color: Color(0x18132A2E), blurRadius: 0, offset: Offset(0, 2)),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onTap,
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: keySize * 0.45,
                      fontWeight: FontWeight.w600,
                      color: accent ? AppColors.brandDark : AppColors.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    return Container(
      padding: EdgeInsets.symmetric(horizontal: tablet ? 12 : 6, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final row in _rows)
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final ch in row.split('')) key(ch, () => onKey(ch)),
            if (row == _rows.last) key('⌫', onBackspace, widthFactor: 1.6, accent: true),
          ]),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          key('空格', () => onKey(' '), widthFactor: 4),
          key("'", () => onKey("'")),
          key('-', () => onKey('-')),
        ]),
      ]),
    );
  }
}
