import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/circular_countdown.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/status_banner.dart';
import '../../../data/models/attendance_session.dart';
import '../viewmodel/teacher_dashboard_viewmodel.dart';

class TeacherDashboardScreen extends ConsumerStatefulWidget {
  const TeacherDashboardScreen({
    super.key,
    required this.sessionId,
    required this.classId,
  });

  final String sessionId;
  final String classId;

  @override
  ConsumerState<TeacherDashboardScreen> createState() =>
      _TeacherDashboardScreenState();
}

class _TeacherDashboardScreenState
    extends ConsumerState<TeacherDashboardScreen> {
  bool _isClosing = false;
  bool _expiredLocally = false;
  Duration _serverClockOffset = Duration.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final offset = await ref
          .read(sessionRepositoryProvider)
          .fetchServerClockOffset();
      if (mounted) {
        setState(() => _serverClockOffset = offset);
      }
    });
  }

  Future<void> _closeSession() async {
    setState(() => _isClosing = true);
    try {
      await ref
          .read(sessionRepositoryProvider)
          .closeAttendanceSession(widget.sessionId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Attendance session closed.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not close session: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isClosing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(liveSessionStreamProvider(widget.sessionId));
    final recordsAsync =
        ref.watch(sessionRecordsStreamProvider(widget.sessionId));
    final attemptsAsync =
        ref.watch(sessionAttemptsStreamProvider(widget.sessionId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Attendance Results'),
      ),
      body: sessionAsync.when(
        loading: () => const AppLoadingView(message: 'Loading session data...'),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: AppErrorBanner(message: 'Session stream error: $err'),
        ),
        data: (session) {
          if (session == null) {
            return const AppEmptyState(
              icon: Icons.event_busy_outlined,
              title: 'Session not found',
              subtitle: 'Unable to find the selected attendance session.',
            );
          }

          final resolvedClassId =
              widget.classId.isNotEmpty ? widget.classId : session.classId;
          final enrollmentsAsync =
              ref.watch(liveClassEnrollmentsProvider(resolvedClassId));

          final authoritativeNow = DateTime.now().add(_serverClockOffset);
          final isActive =
              !_expiredLocally && session.isEffectivelyActive(authoritativeNow);

          if (enrollmentsAsync.isLoading || recordsAsync.isLoading) {
            return const AppLoadingView(
              message: 'Subscribing to real-time attendance...',
            );
          }

          if (enrollmentsAsync.hasError) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: AppErrorBanner(
                message: 'Enrollment stream error: ${enrollmentsAsync.error}',
              ),
            );
          }
          if (recordsAsync.hasError) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: AppErrorBanner(
                message: 'Attendance stream error: ${recordsAsync.error}',
              ),
            );
          }

          final summary = TeacherDashboardSummary.compute(
            enrollments: enrollmentsAsync.valueOrNull ?? const [],
            records: recordsAsync.valueOrNull ?? const [],
            attempts: attemptsAsync.valueOrNull ?? const [],
          );

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SessionStatusBanner(
                isActive: isActive,
                modeLabel: session.mode.label,
                allowedRadiusMeters: session.allowedRadius,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  CircularSessionCountdown(
                    expiryTime: session.expiryTime,
                    totalDurationSeconds: session.durationSeconds,
                    serverClockOffset: _serverClockOffset,
                    size: 112,
                    onExpired: () {
                      if (mounted && !_expiredLocally) {
                        setState(() => _expiredLocally = true);
                      }
                    },
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Attendance Rate',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        Text(
                          '${summary.attendancePercentage.toStringAsFixed(1)}%',
                          key: const Key('attendance_percentage_text'),
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primaryNavy,
                              ),
                        ),
                        if (session.mode == AttendanceMode.locationQuiz &&
                            summary.averageQuizScore != null)
                          Text(
                            'Avg Quiz Score: ${summary.averageQuizScore!.toStringAsFixed(2)} / 5',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.secondaryTeal,
                            ),
                          ),
                        if (isActive) ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _isClosing ? null : _closeSession,
                            icon: const Icon(Icons.stop_circle_outlined),
                            label: Text(_isClosing ? 'Closing...' : 'Close Now'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _MetricTile(
                    label: 'Enrolled',
                    value: '${summary.totalEnrolled}',
                    color: AppTheme.primaryNavy,
                  ),
                  const SizedBox(width: 8),
                  _MetricTile(
                    label: 'Present',
                    value: '${summary.presentCount}',
                    color: AppTheme.acceptedGreen,
                  ),
                  const SizedBox(width: 8),
                  _MetricTile(
                    label: 'Absent',
                    value: '${summary.absentCount}',
                    color: AppTheme.warningAmber,
                  ),
                  const SizedBox(width: 8),
                  _MetricTile(
                    label: 'Rejected',
                    value: '${summary.rejectedCount}',
                    color: AppTheme.rejectedRed,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'Present Students (${summary.presentCount})',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 6),
              if (summary.presentRecords.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No students have checked in yet.'),
                  ),
                )
              else
                ...summary.presentRecords.map(
                  (r) => Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.check_circle_rounded,
                        color: AppTheme.acceptedGreen,
                      ),
                      title: Text(
                        r.studentName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        'Recorded ${DateFormat.jms().format(r.recordedAt)} • ${r.distanceMeters.toStringAsFixed(1)}m',
                      ),
                      trailing: r.quizScore != null
                          ? Chip(
                              backgroundColor: AppTheme.acceptedGreenBg,
                              label: Text(
                                '${r.quizScore}/${r.totalQuestions ?? 5}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.acceptedGreen,
                                ),
                              ),
                            )
                          : const Chip(label: Text('Present')),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                'Absent Students (${summary.absentCount})',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 6),
              if (summary.totalEnrolled == 0)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No students are enrolled in this class yet.'),
                  ),
                )
              else if (summary.absentStudents.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('All enrolled students are present!'),
                  ),
                )
              else
                ...summary.absentStudents.map(
                  (e) => Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.person_off_outlined,
                        color: AppTheme.warningAmber,
                      ),
                      title: Text(e.studentName),
                      subtitle: Text(e.studentEmail),
                    ),
                  ),
                ),
              if (attemptsAsync.hasError) ...[
                const SizedBox(height: 16),
                AppErrorBanner(
                  message:
                      'Could not load rejected attempts: ${attemptsAsync.error}',
                ),
              ] else if (summary.rejectedAttempts.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Rejected Attempts (${summary.rejectedCount})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.rejectedRed,
                      ),
                ),
                const SizedBox(height: 6),
                ...summary.rejectedAttempts.map(
                  (a) => Card(
                    child: ListTile(
                      leading: Icon(
                        a.isMocked
                            ? Icons.gpp_bad_rounded
                            : Icons.cancel_rounded,
                        color: AppTheme.rejectedRed,
                      ),
                      title: Text(
                        '${a.studentName} (${a.reasonCode})',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${a.message}\n${DateFormat.jms().format(a.attemptedAt)}',
                      ),
                      isThreeLine: true,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                color: color.withValues(alpha: 0.9),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
