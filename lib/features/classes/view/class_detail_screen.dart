import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_view.dart';
import '../../../data/models/attendance_session.dart';
import '../viewmodel/classes_viewmodel.dart';

class ClassDetailScreen extends ConsumerWidget {
  const ClassDetailScreen({super.key, required this.classId});

  final String classId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).valueOrNull;
    final classAsync = ref.watch(classDetailProvider(classId));
    final sessionsAsync = ref.watch(classSessionsProvider(classId));
    final isTeacher = user?.isTeacher ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(classAsync.valueOrNull?.name ?? 'Class Details'),
      ),
      body: classAsync.when(
        loading: () => const AppLoadingView(message: 'Loading class...'),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: AppErrorBanner(message: 'Unable to load class: $err'),
        ),
        data: (classModel) {
          if (classModel == null) {
            return const AppEmptyState(
              icon: Icons.error_outline,
              title: 'Class not found',
              subtitle: 'This class may have been removed or access was revoked.',
            );
          }

          final isClassOwner = isTeacher && classModel.teacherId == user?.uid;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        classModel.name,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryNavy,
                            ),
                      ),
                      if (classModel.description.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(classModel.description),
                      ],
                      if (isClassOwner) ...[
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryNavy
                                      .withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.vpn_key_rounded,
                                      size: 18,
                                      color: AppTheme.primaryNavy,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Join Code: ${classModel.joinCode}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.primaryNavy,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: 'Copy join code',
                              icon: const Icon(Icons.copy_rounded),
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: classModel.joinCode),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Join code copied!'),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (!classModel.isActive) ...[
                          const AppErrorBanner(
                            message:
                                'This class is inactive. New attendance sessions cannot be started.',
                          ),
                          const SizedBox(height: 10),
                        ],
                        ElevatedButton.icon(
                          key: const Key('start_session_cta'),
                          onPressed: classModel.isActive
                              ? () => context
                                  .push('/class/$classId/start-session')
                              : null,
                          icon: const Icon(Icons.play_circle_fill_rounded),
                          label: const Text('Start 2-Minute Attendance Session'),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          key: const Key('start_quiz_session_cta'),
                          onPressed: classModel.isActive
                              ? () => context.push(
                                    '/class/$classId/start-session?mode=${AttendanceMode.locationQuiz.value}',
                                  )
                              : null,
                          icon: const Icon(Icons.quiz_rounded),
                          label: const Text('Start Location Quiz / AI Quiz'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Attendance Sessions',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              sessionsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => AppErrorBanner(
                  message: 'Could not load sessions: $err',
                ),
                data: (sessions) {
                  if (sessions.isEmpty) {
                    return const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'No attendance sessions have been started for this class yet.',
                        ),
                      ),
                    );
                  }

                  final now = DateTime.now();
                  return Column(
                    children: sessions.map((session) {
                      final active = session.isEffectivelyActive(now);
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: active
                                ? AppTheme.acceptedGreenBg
                                : Colors.blueGrey.shade100,
                            child: Icon(
                              session.mode == AttendanceMode.locationQuiz
                                  ? Icons.quiz_rounded
                                  : Icons.location_on_rounded,
                              color: active
                                  ? AppTheme.acceptedGreen
                                  : Colors.blueGrey.shade600,
                            ),
                          ),
                          title: Text(
                            session.mode.label,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${DateFormat.yMMMd().add_jm().format(session.startTime)} • ${session.allowedRadius.toStringAsFixed(0)}m radius',
                          ),
                          trailing: Chip(
                            backgroundColor: active
                                ? AppTheme.acceptedGreenBg
                                : Colors.blueGrey.shade100,
                            label: Text(
                              active
                                  ? 'ACTIVE'
                                  : session.status == SessionStatus.closed
                                      ? 'CLOSED'
                                      : 'EXPIRED',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: active
                                    ? AppTheme.acceptedGreen
                                    : Colors.blueGrey.shade700,
                              ),
                            ),
                          ),
                          onTap: () {
                            if (isClassOwner) {
                              context.push(
                                '/teacher/session/${session.sessionId}?classId=$classId',
                              );
                            } else if (session.mode ==
                                AttendanceMode.locationQuiz) {
                              context.push('/student/quiz/${session.sessionId}');
                            } else {
                              context
                                  .push('/student/punch-in/${session.sessionId}');
                            }
                          },
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              if (isClassOwner) ...[
                const SizedBox(height: 18),
                Text(
                  'Enrolled Students',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 8),
                _EnrolledStudentsSection(classId: classId),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _EnrolledStudentsSection extends ConsumerWidget {
  const _EnrolledStudentsSection({required this.classId});

  final String classId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enrollmentsAsync = ref.watch(classEnrollmentsProvider(classId));
    return enrollmentsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) =>
          AppErrorBanner(message: 'Failed to load enrolled students: $err'),
      data: (enrollments) {
        if (enrollments.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No students enrolled yet. Share your join code!'),
            ),
          );
        }
        return Card(
          child: Column(
            children: enrollments
                .map(
                  (e) => ListTile(
                    leading: const Icon(Icons.person_outline_rounded),
                    title: Text(e.studentName),
                    subtitle: Text(e.studentEmail),
                  ),
                )
                .toList(),
          ),
        );
      },
    );
  }
}
