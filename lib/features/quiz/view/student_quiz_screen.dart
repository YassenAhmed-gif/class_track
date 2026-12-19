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
import '../../../data/models/quiz_models.dart';
import '../../attendance/viewmodel/punch_in_viewmodel.dart';
import '../viewmodel/student_quiz_viewmodel.dart';

class StudentQuizScreen extends ConsumerStatefulWidget {
  const StudentQuizScreen({
    super.key,
    required this.sessionId,
    this.initialSession,
    this.initialQuiz,
  });

  final String sessionId;
  final AttendanceSession? initialSession;
  final PublicQuiz? initialQuiz;

  @override
  ConsumerState<StudentQuizScreen> createState() => _StudentQuizScreenState();
}

class _StudentQuizScreenState extends ConsumerState<StudentQuizScreen> {
  final _scrollController = ScrollController();
  bool _locationRequested = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(studentQuizViewModelProvider.notifier).syncServerClock();
    });
  }

  void _ensureLocationLoaded(AttendanceSession session) {
    if (_locationRequested) return;
    _locationRequested = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(studentQuizViewModelProvider.notifier).refreshLocation(session);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = widget.initialSession != null
        ? AsyncValue.data(widget.initialSession)
        : ref.watch(sessionDetailProvider(widget.sessionId));
    final quizAsync = widget.initialQuiz != null
        ? AsyncValue.data(widget.initialQuiz)
        : ref.watch(publicQuizProvider(widget.sessionId));
    final state = ref.watch(studentQuizViewModelProvider);
    final vm = ref.read(studentQuizViewModelProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Location-Restricted Quiz')),
      body: sessionAsync.when(
        loading: () => const AppLoadingView(message: 'Loading quiz session...'),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: AppErrorBanner(message: 'Unable to load session: $err'),
        ),
        data: (session) {
          if (session == null) {
            return const AppEmptyState(
              icon: Icons.event_busy_rounded,
              title: 'Session not found',
              subtitle: 'This quiz session is no longer available.',
            );
          }

          if (session.mode != AttendanceMode.locationQuiz) {
            return AppEmptyState(
              icon: Icons.location_on_rounded,
              title: 'This is a Punch-In Session',
              subtitle:
                  'Open the Location Punch-In screen to record your attendance.',
              action: FilledButton.icon(
                onPressed: () => context.pushReplacement(
                  '/student/punch-in/${session.sessionId}',
                ),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('Open Punch-In Session'),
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

          return quizAsync.when(
            loading: () => const AppLoadingView(message: 'Loading 5 questions...'),
            error: (err, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: AppErrorBanner(message: 'Unable to load quiz: $err'),
            ),
            data: (quiz) {
              if (quiz == null || quiz.questions.length != 5) {
                return const AppEmptyState(
                  icon: Icons.quiz_outlined,
                  title: 'Quiz unavailable',
                  subtitle: 'The 5 quiz questions could not be loaded.',
                );
              }

              final authoritativeNow =
                  DateTime.now().add(state.serverClockOffset);
              final isActive = !state.isSessionExpiredLocally &&
                  session.isEffectivelyActive(authoritativeNow);

              final decision = state.decision;
              final isAlreadyRecorded = decision?.accepted == true ||
                  decision?.code == AttendanceDecisionCode.alreadyRecorded ||
                  existingRecord != null;
              final canSubmit = isActive &&
                  state.allFiveAnswered &&
                  !state.isSubmitting &&
                  !state.isFetchingLocation &&
                  !isAlreadyRecorded;

              return ListView(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                children: [
                  SessionStatusBanner(
                    isActive: isActive,
                    modeLabel: quiz.title,
                    allowedRadiusMeters: session.allowedRadius,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      CircularSessionCountdown(
                        expiryTime: session.expiryTime,
                        totalDurationSeconds: session.durationSeconds,
                        serverClockOffset: state.serverClockOffset,
                        size: 112,
                        onExpired: vm.markExpiredLocally,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Distance to Instructor',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Refresh GPS',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: state.isFetchingLocation
                                          ? null
                                          : () => vm.refreshLocation(session),
                                      icon: const Icon(
                                        Icons.my_location_rounded,
                                        size: 20,
                                      ),
                                    ),
                                  ],
                                ),
                                if (state.isFetchingLocation)
                                  const Text('Fetching GPS...')
                                else if (state.estimatedDistanceMeters != null)
                                  Text(
                                    '${state.estimatedDistanceMeters!.toStringAsFixed(1)}m / ${session.allowedRadius.toStringAsFixed(0)}m',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: state.isEstimatedInsideRadius(
                                        session.allowedRadius,
                                      )
                                          ? AppTheme.acceptedGreen
                                          : AppTheme.rejectedRed,
                                    ),
                                  )
                                else
                                  const Text('Tap the GPS icon to refresh'),
                                const SizedBox(height: 4),
                                Text(
                                  'Answered: ${state.answeredCount} / 5',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (state.failure != null) ...[
                    AppErrorBanner(message: state.failure!.message),
                    const SizedBox(height: 12),
                  ],
                  if (decision != null) ...[
                    AttendanceResultBanner(
                      tone: decision.accepted
                          ? AttendanceBannerTone.accepted
                          : AttendanceBannerTone.rejected,
                      title: decision.accepted
                          ? 'Quiz Submitted & Attendance Confirmed'
                          : 'Submission Rejected',
                      message: decision.message,
                      subtitle: decision.quizScore != null
                          ? 'Server-Verified Score: ${decision.quizScore} / ${decision.totalQuestions ?? 5}'
                          : decision.distanceMeters != null
                              ? 'Verified server distance: ${decision.distanceMeters!.toStringAsFixed(1)}m / ${session.allowedRadius.toStringAsFixed(0)}m allowed'
                              : null,
                    ),
                    const SizedBox(height: 14),
                  ] else if (existingRecord != null) ...[
                    AttendanceResultBanner(
                      tone: AttendanceBannerTone.accepted,
                      title: 'Quiz Already Submitted',
                      message:
                          'Your quiz and attendance have already been recorded.',
                      subtitle: existingRecord.quizScore != null
                          ? 'Server-Verified Score: ${existingRecord.quizScore} / ${existingRecord.totalQuestions ?? 5}'
                          : null,
                    ),
                    const SizedBox(height: 14),
                  ],
                  ...quiz.questions.asMap().entries.map((entry) {
                    final qIdx = entry.key;
                    final q = entry.value;
                    final selected = state.selectedAnswers[qIdx];
                    final isEditable = isActive && !isAlreadyRecorded;

                    return AnimatedOpacity(
                      key: Key('student_q${qIdx}_opacity'),
                      opacity: isEditable ? 1.0 : 0.6,
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Question ${qIdx + 1}: ${q.prompt}',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 8),
                              RadioGroup<int>(
                                groupValue: selected,
                                onChanged: !isEditable
                                    ? (_) {}
                                    : (val) {
                                        if (val != null) {
                                          vm.selectAnswer(
                                            questionIndex: qIdx,
                                            optionIndex: val,
                                          );
                                        }
                                      },
                                child: Column(
                                  children: q.options.asMap().entries.map(
                                    (optEntry) {
                                      final optIdx = optEntry.key;
                                      return RadioListTile<int>(
                                        key: Key('student_q${qIdx}_opt$optIdx'),
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        value: optIdx,
                                        enabled: isEditable,
                                        title: Text(optEntry.value),
                                      );
                                    },
                                  ).toList(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    key: const Key('submit_quiz_button'),
                    onPressed: canSubmit
                        ? () async {
                            final res = await vm.submitQuiz(session);
                            if (res != null &&
                                mounted &&
                                _scrollController.hasClients) {
                              _scrollController.animateTo(
                                0,
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOut,
                              );
                            }
                          }
                        : null,
                    icon: state.isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded),
                    label: Text(
                      decision?.accepted == true
                          ? 'QUIZ SUBMITTED (${decision!.quizScore ?? 0}/5)'
                          : isAlreadyRecorded
                              ? 'QUIZ ALREADY SUBMITTED'
                              : !state.allFiveAnswered
                                  ? 'ANSWER ALL 5 QUESTIONS TO SUBMIT'
                                  : state.isSubmitting
                                      ? 'GRADING ON SERVER...'
                                      : state.isFetchingLocation
                                          ? 'ACQUIRING GPS...'
                                          : 'SUBMIT QUIZ & RECORD ATTENDANCE',
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
