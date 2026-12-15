import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class AmbientGradientScaffold extends StatelessWidget {
  final Widget body;
  final Gradient gradient;
  final Widget? bottomOverlay;

  const AmbientGradientScaffold({
    super.key,
    required this.body,
    this.gradient = AppTheme.homeBackground,
    this.bottomOverlay,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.plumDeepest,
      body: Container(
        decoration: BoxDecoration(gradient: gradient),
        child: Stack(
          children: [
            Positioned(
              top: -80,
              left: -60,
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.sageTop.withOpacity(0.22),
                ),
              ),
            ),
            Positioned(
              bottom: 120,
              right: -70,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.coralSoft.withOpacity(0.12),
                ),
              ),
            ),
            SafeArea(child: body),
            if (bottomOverlay != null)
              Align(
                alignment: Alignment.bottomCenter,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: bottomOverlay!,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class GlassContainer extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final double opacity;
  final Color? tintColor;
  final double? width;
  final double? height;

  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 24,
    this.padding,
    this.opacity = 0.14,
    this.tintColor,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final fill = (tintColor ?? Colors.white).withOpacity(opacity);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          width: width,
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: Colors.white.withOpacity(0.22),
              width: 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class GlassCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final bool isActive;
  final bool showBadge;
  final String? tooltip;

  const GlassCircleButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 46,
    this.isActive = false,
    this.showBadge = false,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final button = GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: isActive
                      ? const LinearGradient(
                          colors: [AppTheme.coralPrimary, AppTheme.coralSoft],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  color: isActive ? null : Colors.white.withOpacity(0.16),
                  border: Border.all(
                    color: Colors.white.withOpacity(isActive ? 0.45 : 0.25),
                    width: 1,
                  ),
                ),
                child: Icon(
                  icon,
                  color: Colors.white,
                  size: size * 0.46,
                ),
              ),
            ),
          ),
          if (showBadge)
            Positioned(
              right: 2,
              top: 2,
              child: Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.coralPrimary,
                ),
              ),
            ),
        ],
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

class ScanRingGauge extends StatelessWidget {
  final double progress;
  final String valueText;
  final String label;
  final double size;

  const ScanRingGauge({
    super.key,
    required this.progress,
    required this.valueText,
    required this.label,
    this.size = 186,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _RingGaugePainter(progress: progress.clamp(0.0, 1.0)),
          ),
          Container(
            width: size * 0.56,
            height: size * 0.56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.12),
              border: Border.all(color: Colors.white.withOpacity(0.24)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.document_scanner_rounded,
                  color: AppTheme.coralSoft,
                  size: 20,
                ),
                const SizedBox(height: 2),
                Text(
                  valueText,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withOpacity(0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RingGaugePainter extends CustomPainter {
  final double progress;

  _RingGaugePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width / 2 - 4;
    final innerRadius = outerRadius - 24;

    const totalTicks = 48;
    final tickPaint = Paint()
      ..color = Colors.white.withOpacity(0.32)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < totalTicks; i++) {
      final angle = -math.pi / 2 + (2 * math.pi * i / totalTicks);
      final p1 = Offset(
        center.dx + math.cos(angle) * innerRadius,
        center.dy + math.sin(angle) * innerRadius,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * outerRadius,
        center.dy + math.sin(angle) * outerRadius,
      );
      canvas.drawLine(p1, p2, tickPaint);
    }

    final arcRadius = (outerRadius + innerRadius) / 2;
    final arcRect = Rect.fromCircle(center: center, radius: arcRadius);
    final sweep = 2 * math.pi * progress;

    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24
      ..strokeCap = StrokeCap.butt
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 1.5 * math.pi,
        colors: const [
          AppTheme.coralPrimary,
          AppTheme.coralSoft,
          Color(0x88FFFFFF),
        ],
        stops: const [0.0, 0.55, 1.0],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(arcRect);

    canvas.drawArc(arcRect, -math.pi / 2, sweep, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _RingGaugePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class OrganicScanOrb extends StatefulWidget {
  final double size;
  final VoidCallback? onTap;

  const OrganicScanOrb({
    super.key,
    this.size = 180,
    this.onTap,
  });

  @override
  State<OrganicScanOrb> createState() => _OrganicScanOrbState();
}

class _OrganicScanOrbState extends State<OrganicScanOrb>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) {
          final pulse = 1.0 + math.sin(_ctrl.value * 2 * math.pi) * 0.04;
          return Transform.scale(
            scale: pulse,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.coralPrimary.withOpacity(0.35),
                    blurRadius: 36,
                    spreadRadius: 4,
                  ),
                ],
                gradient: const RadialGradient(
                  center: Alignment(0.35, -0.25),
                  radius: 0.9,
                  colors: [
                    Color(0xFFFF9B76),
                    Color(0xFF9C462F),
                    Color(0xFF2B120F),
                    Color(0xFF140807),
                  ],
                  stops: [0.0, 0.35, 0.72, 1.0],
                ),
              ),
              child: CustomPaint(
                painter: _OrbRibbonPainter(phase: _ctrl.value * 2 * math.pi),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _OrbRibbonPainter extends CustomPainter {
  final double phase;

  _OrbRibbonPainter({required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: radius)),
    );

    for (int i = 0; i < 6; i++) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10 - i * 1.1
        ..color = Color.lerp(
          const Color(0xFFFFAD8A),
          const Color(0xFF4A1D16),
          i / 6,
        )!
            .withOpacity(0.55);

      final path = Path();
      final yBase = size.height * (0.2 + i * 0.12);
      path.moveTo(-10, yBase);
      path.cubicTo(
        size.width * 0.3,
        yBase - 24 * math.sin(phase + i),
        size.width * 0.7,
        yBase + 26 * math.cos(phase + i * 0.7),
        size.width + 10,
        yBase - 8,
      );
      canvas.drawPath(path, paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OrbRibbonPainter oldDelegate) =>
      oldDelegate.phase != phase;
}
