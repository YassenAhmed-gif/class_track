import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../constants/app_constants.dart';
import '../theme/app_theme.dart';

/// Explicit Animation: Circular countdown driven by AnimationController + Tween
/// + SingleTickerProviderStateMixin (vsync) with proper disposal.
///
/// Represents remaining session time relative to the server-authoritative
/// [expiryTime] adjusted by [serverClockOffset].
class CircularSessionCountdown extends StatefulWidget {
  const CircularSessionCountdown({
    super.key,
    required this.expiryTime,
    this.totalDurationSeconds = AppConstants.sessionDurationSeconds,
    this.serverClockOffset = Duration.zero,
    this.nowProvider,
    this.size = 136,
    this.onExpired,
  });

  final DateTime expiryTime;
  final int totalDurationSeconds;
  final Duration serverClockOffset;
  final DateTime Function()? nowProvider;
  final double size;
  final VoidCallback? onExpired;

  @override
  State<CircularSessionCountdown> createState() =>
      _CircularSessionCountdownState();
}

class _CircularSessionCountdownState extends State<CircularSessionCountdown>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _progressAnimation;
  bool _expiredNotified = false;

  DateTime _authoritativeNow() {
    final baseNow = widget.nowProvider?.call() ?? DateTime.now();
    return baseNow.add(widget.serverClockOffset);
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _controller.addStatusListener(_handleStatus);
    _syncControllerToExpiry();
  }

  @override
  void didUpdateWidget(covariant CircularSessionCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expiryTime != widget.expiryTime ||
        oldWidget.serverClockOffset != widget.serverClockOffset ||
        oldWidget.totalDurationSeconds != widget.totalDurationSeconds) {
      _expiredNotified = false;
      _syncControllerToExpiry();
    }
  }

  void _syncControllerToExpiry() {
    final remaining = widget.expiryTime.difference(_authoritativeNow());
    final totalMs = widget.totalDurationSeconds * 1000;

    if (remaining <= Duration.zero || totalMs <= 0) {
      _controller.stop();
      _controller.duration = const Duration(milliseconds: 1);
      _progressAnimation = Tween<double>(begin: 0.0, end: 0.0).animate(_controller);
      _controller.value = 1.0;
      _notifyExpiredOnce();
      return;
    }

    final initialFraction = (remaining.inMilliseconds / totalMs).clamp(0.0, 1.0);
    _controller.stop();
    _controller.duration = remaining;
    _progressAnimation = Tween<double>(
      begin: initialFraction,
      end: 0.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.linear));
    _controller.forward(from: 0.0);
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _notifyExpiredOnce();
    }
  }

  void _notifyExpiredOnce() {
    if (_expiredNotified) return;
    _expiredNotified = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onExpired?.call();
      }
    });
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final fraction = _progressAnimation.value.clamp(0.0, 1.0);
        final remainingSeconds =
            (fraction * widget.totalDurationSeconds).ceil().clamp(0, widget.totalDurationSeconds);
        final minutes = (remainingSeconds ~/ 60).toString().padLeft(2, '0');
        final seconds = (remainingSeconds % 60).toString().padLeft(2, '0');

        final Color ringColor = remainingSeconds <= 0
            ? AppTheme.rejectedRed
            : remainingSeconds <= 30
                ? AppTheme.warningAmber
                : AppTheme.secondaryTeal;

        final ringSize = widget.size.r.clamp(88.0, 160.0);
        return Semantics(
          label: 'Session time remaining: $minutes minutes $seconds seconds',
          child: RepaintBoundary(
            child: SizedBox(
              width: ringSize,
              height: ringSize,
              child: CustomPaint(
                painter: _CountdownRingPainter(
                  progress: fraction,
                  ringColor: ringColor,
                  trackColor: ringColor.withValues(alpha: 0.16),
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$minutes:$seconds',
                            key: const Key('countdown_timer_text'),
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 22.sp,
                                  color: ringColor,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            remainingSeconds > 0 ? 'REMAINING' : 'EXPIRED',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: ringColor.withValues(alpha: 0.85),
                                  letterSpacing: 1.0,
                                  fontSize: 10.sp,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CountdownRingPainter extends CustomPainter {
  const _CountdownRingPainter({
    required this.progress,
    required this.ringColor,
    required this.trackColor,
  });

  final double progress;
  final Color ringColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 10.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final progressPaint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final sweepAngle = 2 * math.pi * progress;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweepAngle,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CountdownRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.ringColor != ringColor ||
        oldDelegate.trackColor != trackColor;
  }
}
