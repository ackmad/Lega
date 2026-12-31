import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

String formatScanCount(int count) => count.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => '.',
);

/// A measured ring when the stage has a total, and an indeterminate ring otherwise.
class ScanVisual extends StatefulWidget {
  const ScanVisual({
    super.key,
    required this.value,
    required this.paused,
    this.active = true,
    this.processed = 0,
    this.status,
    this.countLabel,
  });

  final double? value;
  final bool paused;
  final bool active;
  final int processed;
  final String? status;
  final String? countLabel;

  @override
  State<ScanVisual> createState() => _ScanVisualState();
}

class _ScanVisualState extends State<ScanVisual>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbit = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(ScanVisual oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  void _syncMotion() {
    if (widget.paused ||
        !widget.active ||
        MediaQuery.disableAnimationsOf(context)) {
      _orbit.stop();
    } else if (!_orbit.isAnimating) {
      _orbit.repeat();
    }
  }

  @override
  void dispose() {
    _orbit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still =
        widget.paused ||
        !widget.active ||
        MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = math.min(320.0, constraints.maxWidth);
        final ring = size * .64;
        final value = widget.value?.clamp(0.0, 1.0);
        final status =
            widget.status ?? (widget.paused ? 'Dijeda' : 'Sedang memindai…');
        final count =
            widget.countLabel ??
            '${formatScanCount(widget.processed)} file diperiksa';
        return Center(
          child: SizedBox.square(
            dimension: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: CustomPaint(painter: _OrbitGuide(ring)),
                  ),
                ),
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _orbit,
                    builder: (context, _) => Stack(
                      alignment: Alignment.center,
                      children: [
                        for (final (index, icon) in _mediaIcons.indexed)
                          _OrbitIcon(
                            index: index,
                            icon: icon,
                            size: size,
                            phase: _orbit.value * 2 * math.pi,
                            flowing: !still,
                          ),
                      ],
                    ),
                  ),
                ),
                SizedBox.square(
                  dimension: ring,
                  child: value == null
                      ? RotationTransition(
                          turns: _orbit,
                          child: CustomPaint(
                            painter: const _ScanRing(value: null, angle: 0),
                          ),
                        )
                      : TweenAnimationBuilder<double>(
                          tween: Tween(end: value),
                          duration: still
                              ? Duration.zero
                              : const Duration(milliseconds: 350),
                          builder: (context, progress, _) => CustomPaint(
                            painter: _ScanRing(value: progress, angle: 0),
                          ),
                        ),
                ),
                Semantics(
                  label: status,
                  value: value == null
                      ? count
                      : '${(value * 100).floor()}%, $count',
                  excludeSemantics: true,
                  child: SizedBox(
                    width: ring * .77,
                    height: ring * .70,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            value == null
                                ? (widget.paused ? 'Dijeda' : 'Memindai')
                                : '${(value * 100).floor()}%',
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (value != null ||
                              (status != 'Dijeda' &&
                                  status != 'Sedang memindai…'))
                            Text(
                              status,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          Text(
                            count,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondaryAccessible,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

const _mediaIcons = [
  (Icons.photo_rounded, Color(0xFF0284C7)),
  (Icons.folder_rounded, Color(0xFFD97706)),
  (Icons.video_library_rounded, Color(0xFF0D9488)),
  (Icons.description_rounded, Color(0xFF6366F1)),
  (Icons.auto_awesome_rounded, Color(0xFFCA8A04)),
  (Icons.auto_awesome_rounded, Color(0xFF0D9488)),
];

class _OrbitIcon extends StatelessWidget {
  const _OrbitIcon({
    required this.index,
    required this.icon,
    required this.size,
    required this.phase,
    required this.flowing,
  });

  final int index;
  final (IconData, Color) icon;
  final double size, phase;
  final bool flowing;

  @override
  Widget build(BuildContext context) {
    final sparkle = index >= 4;
    final angle =
        [-145.0, -35.0, 35.0, 145.0, -90.0, 90.0][index] * math.pi / 180;
    // Each particle fades at both ends, so wrapping the phase is invisible.
    final t = flowing ? (phase / (2 * math.pi) + index / 6) % 1 : 0.0;
    final eased = t * t * (3 - 2 * t);
    final spiralAngle = angle + t * 1.35;
    final radius = size * (.435 - .40 * eased);
    final opacity = flowing ? (math.sin(math.pi * t) * 3).clamp(0.0, 1.0) : 1.0;
    final iconSize = size * (sparkle ? .048 : .105);
    return ExcludeSemantics(
      child: Transform.translate(
        offset: Offset(
          math.cos(spiralAngle) * radius,
          math.sin(spiralAngle) * radius,
        ),
        child: Transform.rotate(
          angle: flowing ? t * .35 : 0,
          child: Transform.scale(
            scale: 1 - .72 * eased,
            child: Opacity(
              opacity: opacity,
              child: Icon(icon.$1, size: iconSize, color: icon.$2),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbitGuide extends CustomPainter {
  const _OrbitGuide(this.ring);
  final double ring;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFD9EEE9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(size.center(Offset.zero), size.width * .435, paint);
  }

  @override
  bool shouldRepaint(_OrbitGuide old) => old.ring != ring;
}

class _ScanRing extends CustomPainter {
  const _ScanRing({required this.value, required this.angle});
  final double? value;
  final double angle;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(size.width * .035);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .065
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFDCECEB);
    canvas.drawOval(rect, paint);
    paint.shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF0EA5E9), Color(0xFF0D9488), Color(0xFF10B981)],
    ).createShader(rect);
    canvas.drawArc(
      rect,
      -math.pi / 2 + (value == null ? angle : 0),
      2 * math.pi * (value ?? .24),
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_ScanRing old) => old.value != value || old.angle != angle;
}
