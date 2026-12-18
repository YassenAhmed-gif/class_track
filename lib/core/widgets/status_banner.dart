import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum AttendanceBannerTone { neutral, accepted, rejected }

/// Implicit Animation #1: AnimatedContainer
/// Smoothly transitions container color, border, and elevation to Green for
/// accepted attendance and Red for rejected attendance.
class AttendanceResultBanner extends StatelessWidget {
  const AttendanceResultBanner({
    super.key,
    required this.tone,
    required this.title,
    required this.message,
    this.subtitle,
  });

  final AttendanceBannerTone tone;
  final String title;
  final String message;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, IconData icon) = switch (tone) {
      AttendanceBannerTone.accepted => (
          AppTheme.acceptedGreenBg,
          AppTheme.acceptedGreen,
          Icons.check_circle_rounded,
        ),
      AttendanceBannerTone.rejected => (
          AppTheme.rejectedRedBg,
          AppTheme.rejectedRed,
          Icons.cancel_rounded,
        ),
      AttendanceBannerTone.neutral => (
          Colors.white,
          AppTheme.primaryNavy,
          Icons.info_outline_rounded,
        ),
    };

    return AnimatedContainer(
      key: const Key('attendance_result_animated_container'),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      width: double.infinity,
      padding: EdgeInsets.all(tone == AttendanceBannerTone.neutral ? 14 : 18),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: fg.withValues(alpha: tone == AttendanceBannerTone.neutral ? 0.25 : 0.7),
          width: tone == AttendanceBannerTone.neutral ? 1.0 : 1.8,
        ),
        boxShadow: tone == AttendanceBannerTone.neutral
            ? const []
            : [
                BoxShadow(
                  color: fg.withValues(alpha: 0.14),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: fg, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: fg.withValues(alpha: 0.92),
                      ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: fg.withValues(alpha: 0.8),
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Implicit Animation #2: AnimatedSwitcher
/// Smoothly transitions the Session Active / Session Expired status banner.
class SessionStatusBanner extends StatelessWidget {
  const SessionStatusBanner({
    super.key,
    required this.isActive,
    required this.modeLabel,
    required this.allowedRadiusMeters,
  });

  final bool isActive;
  final String modeLabel;
  final double allowedRadiusMeters;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(animation),
            child: child,
          ),
        );
      },
      child: isActive
          ? Container(
              key: const ValueKey('session_active_banner'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.acceptedGreenBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppTheme.acceptedGreen.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.sensors_rounded,
                    color: AppTheme.acceptedGreen,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Session Active',
                          style: TextStyle(
                            color: AppTheme.acceptedGreen,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          '$modeLabel • Allowed radius: ${allowedRadiusMeters.toStringAsFixed(0)}m',
                          style: TextStyle(
                            color: AppTheme.acceptedGreen.withValues(alpha: 0.85),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : Container(
              key: const ValueKey('session_expired_banner'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.rejectedRedBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppTheme.rejectedRed.withValues(alpha: 0.4),
                ),
              ),
              child: const Row(
                children: [
                  Icon(Icons.timer_off_rounded, color: AppTheme.rejectedRed),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Session Expired — Attendance Closed',
                      style: TextStyle(
                        color: AppTheme.rejectedRed,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
