import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// 双风格背景容器：
/// - 金水相生模式：通透银河夜空 + 墨海深黛蓝 + 极简星宿太极细线环 + 柔化《金光神咒》水雾暗纹
/// - 仿宣纸模式：温润古宣纸渐变底
class CelestialWaterBackdrop extends StatelessWidget {
  final Widget child;
  final bool showMantraWatermark;
  final Color? accentTint;

  const CelestialWaterBackdrop({
    super.key,
    required this.child,
    this.showMantraWatermark = false,
    this.accentTint,
  });

  static const String _mantraLeft = '天地玄宗万炁本根广修亿劫证吾神通';
  static const String _mantraRight = '三界内外惟道独尊体有金光覆映吾身';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!isDark) {
      final topPaper = accentTint != null
          ? Color.lerp(AppTheme.paperDeep, accentTint!, 0.10)!
          : AppTheme.paperDeep;
      return Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  topPaper,
                  AppTheme.paperBg,
                  AppTheme.paperSurface,
                ],
                stops: const [0.0, 0.45, 1.0],
              ),
            ),
          ),
          child,
        ],
      );
    }

    final topColor = accentTint != null
        ? Color.lerp(const Color(0xFF1A3554), accentTint!, 0.14)!
        : const Color(0xFF1B3656);

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                topColor,
                const Color(0xFF13263E),
                AppTheme.deepSeaBg,
              ],
              stops: const [0.0, 0.45, 1.0],
            ),
          ),
        ),
        IgnorePointer(
          child: CustomPaint(
            painter: _StarTaijiMistPainter(),
          ),
        ),
        if (showMantraWatermark)
          IgnorePointer(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 96),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _verticalMantra(_mantraLeft),
                    _verticalMantra(_mantraRight),
                  ],
                ),
              ),
            ),
          ),
        child,
      ],
    );
  }

  Widget _verticalMantra(String text) {
    final chars = text.split('');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: chars
          .map(
            (ch) => Text(
              ch,
              style: TextStyle(
                fontFamily: 'LXGWWenKai',
                fontSize: 10.5,
                height: 1.28,
                color: AppTheme.paleGold.withValues(alpha: 0.11),
                letterSpacing: 1.0,
              ),
            ),
          )
          .toList(),
    );
  }
}

class _StarTaijiMistPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cloudPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.0, -0.62),
        radius: 0.85,
        colors: [
          AppTheme.celestialBlue.withValues(alpha: 0.13),
          AppTheme.paleGold.withValues(alpha: 0.04),
          Colors.transparent,
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, cloudPaint);

    final center = Offset(size.width * 0.5, size.height * 0.26);
    final radius = math.min(size.width, size.height) * 0.27;

    final outerRing = Paint()
      ..color = AppTheme.paleGold.withValues(alpha: 0.09)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    final innerRing = Paint()
      ..color = AppTheme.moonSilver.withValues(alpha: 0.07)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;

    canvas.drawCircle(center, radius, outerRing);
    canvas.drawCircle(center, radius * 0.86, innerRing);

    final r = radius * 0.86;
    final sPath = Path()
      ..moveTo(center.dx, center.dy - r)
      ..arcTo(
        Rect.fromCircle(
          center: Offset(center.dx, center.dy - r / 2),
          radius: r / 2,
        ),
        -math.pi / 2,
        math.pi,
        false,
      )
      ..arcTo(
        Rect.fromCircle(
          center: Offset(center.dx, center.dy + r / 2),
          radius: r / 2,
        ),
        -math.pi / 2,
        -math.pi,
        false,
      );
    canvas.drawPath(sPath, innerRing);

    final dotPaint = Paint()..color = AppTheme.paleGold.withValues(alpha: 0.12);
    canvas.drawCircle(Offset(center.dx, center.dy - r / 2), 2.5, dotPaint);
    canvas.drawCircle(Offset(center.dx, center.dy + r / 2), 2.5, dotPaint);

    final starPaint = Paint()..color = AppTheme.moonSilver.withValues(alpha: 0.22);
    const starCoords = [
      (0.12, 0.08, 1.2),
      (0.24, 0.14, 0.9),
      (0.36, 0.06, 1.4),
      (0.68, 0.09, 1.3),
      (0.82, 0.16, 1.0),
      (0.90, 0.07, 1.1),
      (0.18, 0.24, 0.9),
      (0.77, 0.27, 1.2),
      (0.45, 0.12, 0.8),
      (0.58, 0.18, 1.0),
    ];
    for (final s in starCoords) {
      canvas.drawCircle(
        Offset(size.width * s.$1, size.height * s.$2),
        s.$3,
        starPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
