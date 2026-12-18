import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/circular_countdown.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/status_banner.dart';
import '../../../data/models/attendance_decision.dart';
import '../../../data/models/attendance_session.dart';
import '../viewmodel/punch_in_viewmodel.dart';

class PunchInScreen extends ConsumerStatefulWidget {
  const PunchInScreen({
    super.key,
    required this.sessionId,
    this.initialSession,
  });

  final String sessionId;
  final AttendanceSession? initialSession;

  @override
  ConsumerState<PunchInScreen> createState() => _PunchInScreenState();
}

class _PunchInScreenState extends ConsumerState<PunchInScreen> {
  bool _locationRequested = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(punchInViewModelProvider.notifier).syncServerClock();
    });
  }

  void _ensureLocationLoaded(AttendanceSession session) {
    if (_locationRequested) return;
    _locationRequested = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(punchInViewModelProvider.notifier).refreshLocation(session);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = widget.initialSession != null
        ? AsyncValue.data(widget.initialSession)
        : ref.watch(sessionDetailProvider(widget.sessionId));
    final state = ref.watch(punchInViewModelProvider);
    final vm = ref.read(punchInViewModelProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Location Punch-In')),
      body: sessionAsync.when(
        loading: () => const AppLoadingView(message: 'Loading attendance session...'),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: AppErrorBanner(message: 'Unable to load session: $err'),
        ),
        data: (session) {
          if (session == null) {
            return const AppEmptyState(
              icon: Icons.event_busy_rounded,
              title: 'Session not found',
              subtitle: 'This attendance session does not exist or is unavailable.',
            );
          }

          if (session.mode != AttendanceMode.locationPunchIn) {
            return AppEmptyState(
              icon: Icons.quiz_rounded,
              title: 'This is a Quiz Session',
              subtitle:
                  'Open the Location-Restricted Quiz screen to submit your answers and attendance.',
              action: FilledButton.icon(
                onPressed: () =>
                    context.pushReplacement('/student/quiz/${session.sessionId}'),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('Open Quiz Session'),
              ),
            );
          }

          _ensureLocationLoaded(session);

          final user = widget.initialSession != null
              ? null
              : ref.watch(authStateProvider).valueOrNull;
          final existingRecord = user == null
              ? null
              : ref
                  .watch(
                    studentSessionRecordProvider(
                      (sessionId: session.sessionId, studentId: user.uid),
                    ),
                  )
                  .valueOrNull;

          final authoritativeNow = DateTime.now().add(state.serverClockOffset);
          final isActive = !state.isSessionExpiredLocally &&
              session.isEffectivelyActive(authoritativeNow);

          final decision = state.decision;
          final isAlreadyRecorded = decision?.accepted == true ||
              decision?.code == AttendanceDecisionCode.alreadyRecorded ||
              existingRecord != null;

          final AttendanceBannerTone bannerTone;
          final String bannerTitle;
          final String bannerMessage;
          String? bannerSubtitle;

          if (decision != null) {
            bannerTone = decision.accepted
                ? AttendanceBannerTone.accepted
                : AttendanceBannerTone.rejected;
            bannerTitle = decision.accepted
                ? 'Attendance Accepted'
                : 'Attendance Rejected';
            bannerMessage = decision.message;
            if (decision.distanceMeters != null) {
              bannerSubtitle =
                  'Verified server distance: ${decision.distanceMeters!.toStringAsFixed(1)}m / ${session.allowedRadius.toStringAsFixed(0)}m allowed';
            }
          } else if (existingRecord != null) {
            bannerTone = AttendanceBannerTone.accepted;
            bannerTitle = 'Attendance Already Recorded';
            bannerMessage =
                'Your attendance for this session has already been confirmed.';
            bannerSubtitle =
                'Verified server distance: ${existingRecord.distanceMeters.toStringAsFixed(1)}m / ${session.allowedRadius.toStringAsFixed(0)}m allowed';
          } else {
            bannerTone = AttendanceBannerTone.neutral;
            bannerTitle = 'Ready to Punch In';
            bannerMessage =
                'Your GPS coordinates will be verified securely by the server.';
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SessionStatusBanner(
                isActive: isActive,
                modeLabel: session.mode.label,
                allowedRadiusMeters: session.allowedRadius,
              ),
              const SizedBox(height: 18),
              Center(
                child: CircularSessionCountdown(
                  expiryTime: session.expiryTime,
                  totalDurationSeconds: session.durationSeconds,
                  serverClockOffset: state.serverClockOffset,
                  onExpired: vm.markExpiredLocally,
                ),
              ),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Your Distance to Instructor',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          IconButton(
                            tooltip: 'Refresh GPS',
                            onPressed: state.isFetchingLocation
                                ? null
                                : () => vm.refreshLocation(session),
                            icon: const Icon(Icons.my_location_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (state.isFetchingLocation)
                        const Row(
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Text('Obtaining GPS location...'),
                          ],
                        )
                      else if (state.estimatedDistanceMeters != null) ...[
                        Text(
                          '${state.estimatedDistanceMeters!.toStringAsFixed(1)} meters',
                          key: const Key('estimated_distance_text'),
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: state.isEstimatedInsideRadius(
                                  session.allowedRadius,
                                )
                                    ? AppTheme.acceptedGreen
                                    : AppTheme.rejectedRed,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          state.isEstimatedInsideRadius(session.allowedRadius)
                              ? 'Within allowed radius (${session.allowedRadius.toStringAsFixed(0)}m)'
                              : 'Outside allowed area (${session.allowedRadius.toStringAsFixed(0)}m max)',
                          style: TextStyle(
                            color: state.isEstimatedInsideRadius(
                              session.allowedRadius,
                            )
                                ? AppTheme.acceptedGreen
                                : AppTheme.rejectedRed,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ] else
                        const Text(
                          'Tap the GPS icon to measure your distance.',
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (state.failure != null) ...[
                AppErrorBanner(
                  message: state.failure!.message,
                  onRetry: state.studentLocation != null && isActive && !isAlreadyRecorded
                      ? () => vm.submitPunchIn(session)
                      : () => vm.refreshLocation(session),
                ),
                const SizedBox(height: 12),
              ],
              AttendanceResultBanner(
                tone: bannerTone,
                title: bannerTitle,
                message: bannerMessage,
                subtitle: bannerSubtitle,
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                key: const Key('punch_in_submit_button'),
                onPressed: (!isActive ||
                        state.isSubmitting ||
                        state.isFetchingLocation ||
                        isAlreadyRecorded)
                    ? null
                    : () => vm.submitPunchIn(session),
                icon: state.isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.fingerprint_rounded),
                label: Text(
                  isAlreadyRecorded
                      ? 'ATTENDANCE RECORDED'
                      : state.isSubmitting
                          ? 'VERIFYING WITH SERVER...'
                          : state.isFetchingLocation
                              ? 'ACQUIRING GPS...'
                              : 'PUNCH IN',
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
