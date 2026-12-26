import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// 「金水相生 · 墨海星河」通透水雾背景
/// - 上半屏通透深邃银河夜空与淡云，清旷不压抑
/// - 远山云气间极淡星宿太极细线环（无厚重石盘）
/// - 可选底部左右极淡《金光神咒》三十二字竖排水雾暗纹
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
    final topColor = accentTint != null
        ? Color.lerp(const Color(0xFF1A3554), accentTint!, 0.14)!
        : const Color(0xFF1B3656);

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. 通透银河夜空 -> 墨海深黛 -> 藏青水雾渐变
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

        // 2. 极简星宿细线太极环与淡云星点
        IgnorePointer(
          child: CustomPaint(
            painter: _StarTaijiMistPainter(),
          ),
        ),

        // 3. 底部左右极淡《金光神咒》竖排水雾暗纹（不干扰前景阅读）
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

        // 4. 前景页面内容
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
    // Soft moonlit cloud glow in upper third (gives airy breathability)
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

    // Minimalist hairline constellation Taiji ring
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

    // Delicate S-curve Yin-Yang divider inside inner ring
    final r = radius * 0.86;
    final sPath = Path()
      ..moveTo(center.dx, center.dy - r)
      ..arcTo(
        Rect.fromCircle(center: Offset(center.dx, center.dy - r / 2), radius: r / 2),
        -math.pi / 2,
        math.pi,
        false,
      )
      ..arcTo(
        Rect.fromCircle(center: Offset(center.dx, center.dy + r / 2), radius: r / 2),
        -math.pi / 2,
        -math.pi,
        false,
      );
    canvas.drawPath(sPath, innerRing);

    // Two tiny starlight eyes
    final dotPaint = Paint()..color = AppTheme.paleGold.withValues(alpha: 0.12);
    canvas.drawCircle(Offset(center.dx, center.dy - r / 2), 2.5, dotPaint);
    canvas.drawCircle(Offset(center.dx, center.dy + r / 2), 2.5, dotPaint);

    // Subtle scattered stars in the upper Milky Way sky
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
