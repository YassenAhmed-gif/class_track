import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_view.dart';
import '../../../data/models/attendance_session.dart';
import '../../../data/models/quiz_models.dart';
import '../../quiz/view/quiz_builder_screen.dart';
import '../viewmodel/start_session_viewmodel.dart';

class StartSessionScreen extends ConsumerStatefulWidget {
  const StartSessionScreen({
    super.key,
    required this.classId,
    this.initialMode = AttendanceMode.locationPunchIn,
  });

  final String classId;
  final AttendanceMode initialMode;

  @override
  ConsumerState<StartSessionScreen> createState() => _StartSessionScreenState();
}

class _StartSessionScreenState extends ConsumerState<StartSessionScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final vm = ref.read(startSessionViewModelProvider.notifier);
      vm.setMode(widget.initialMode);
      vm.captureTeacherLocation();
    });
  }

  Future<void> _openQuizBuilder({bool startWithAi = false}) async {
    final current = ref.read(startSessionViewModelProvider);
    final result = await Navigator.of(context).push<QuizBuilderResult>(
      MaterialPageRoute(
        builder: (_) => QuizBuilderScreen(
          initialTitle: current.quizTitle,
          initialQuestions: current.quizQuestions,
          openAiGeneratorInitially: startWithAi,
        ),
      ),
    );
    if (result != null && mounted) {
      ref.read(startSessionViewModelProvider.notifier).setApprovedQuiz(
            title: result.title,
            questions: result.questions,
          );
    }
  }

  Future<void> _launchSession() async {
    final session = await ref
        .read(startSessionViewModelProvider.notifier)
        .startSession(classId: widget.classId);
    if (session != null && mounted) {
      context.pushReplacement(
        '/teacher/session/${session.sessionId}?classId=${widget.classId}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(startSessionViewModelProvider);
    final vm = ref.read(startSessionViewModelProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Start Attendance Session')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (state.failure != null) ...[
            AppErrorBanner(message: state.failure!.message),
            const SizedBox(height: 12),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '1. Attendance Mode',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<AttendanceMode>(
                    segments: const [
                      ButtonSegment(
                        value: AttendanceMode.locationPunchIn,
                        icon: Icon(Icons.location_on_rounded),
                        label: Text('Punch-In'),
                      ),
                      ButtonSegment(
                        value: AttendanceMode.locationQuiz,
                        icon: Icon(Icons.quiz_rounded),
                        label: Text('Location Quiz'),
                      ),
                    ],
                    selected: {state.mode},
                    onSelectionChanged: (set) => vm.setMode(set.first),
                  ),
                  const SizedBox(height: 14),
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.timer_outlined, color: AppTheme.primaryNavy),
                    title: Text('Session Duration: 120 seconds (2 minutes)'),
                    subtitle: Text(
                      'Fixed server-authoritative window synced to backend clock.',
                    ),
                  ),
                ],
              ),
            ),
          ),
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
                        '2. Allowed Radius',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      Chip(
                        label: Text(
                          '${state.allowedRadiusMeters.toStringAsFixed(0)} m',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: state.allowedRadiusMeters.clamp(
                      AppConstants.minAllowedRadiusMeters,
                      AppConstants.maxAllowedRadiusMeters,
                    ),
                    min: AppConstants.minAllowedRadiusMeters,
                    max: AppConstants.maxAllowedRadiusMeters,
                    divisions: 99,
                    label: '${state.allowedRadiusMeters.toStringAsFixed(0)}m',
                    onChanged: vm.setAllowedRadius,
                  ),
                  Text(
                    'Students at distance <= ${state.allowedRadiusMeters.toStringAsFixed(0)} meters are accepted.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '3. Classroom GPS Location',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 8),
                  if (state.isFetchingLocation)
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                      title: Text('Acquiring classroom GPS fix...'),
                    )
                  else if (state.teacherLocation != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.my_location_rounded,
                        color: AppTheme.acceptedGreen,
                      ),
                      title: Text(
                        '${state.teacherLocation!.latitude.toStringAsFixed(6)}, '
                        '${state.teacherLocation!.longitude.toStringAsFixed(6)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        state.teacherLocation!.accuracyMeters >
                                AppConstants.maxAllowedAccuracyMeters
                            ? 'Accuracy: ±${state.teacherLocation!.accuracyMeters.toStringAsFixed(1)}m (low — consider refreshing)'
                            : 'Accuracy: ±${state.teacherLocation!.accuracyMeters.toStringAsFixed(1)}m',
                      ),
                    )
                  else
                    const Text('Location not captured yet.'),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: state.isFetchingLocation
                        ? null
                        : vm.captureTeacherLocation,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Refresh GPS Location'),
                  ),
                ],
              ),
            ),
          ),
          if (state.mode == AttendanceMode.locationQuiz)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '4. 5-Question Quiz Configuration',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    if (state.hasValidQuiz)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.check_circle_rounded,
                          color: AppTheme.acceptedGreen,
                        ),
                        title: Text(state.quizTitle),
                        subtitle: const Text(
                          '5 validated questions ready (answer key stays server-side).',
                        ),
                      )
                    else
                      const Text(
                        'Build 5 multiple-choice questions manually or generate drafts with AI and review/edit them.',
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _openQuizBuilder(startWithAi: false),
                            icon: const Icon(Icons.edit_note_rounded),
                            label: Text(
                              state.hasValidQuiz ? 'Edit Quiz' : 'Manual Quiz',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () => _openQuizBuilder(startWithAi: true),
                            icon: const Icon(Icons.auto_awesome_rounded),
                            label: const Text('AI Generator'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            key: const Key('launch_attendance_session_button'),
            onPressed: state.canStartSession ? _launchSession : null,
            icon: state.isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.rocket_launch_rounded),
            label: Text(
              state.isSubmitting
                  ? 'Starting Session...'
                  : 'Start 2-Minute Session Now',
            ),
          ),
        ],
      ),
    );
  }
}

class QuizBuilderResult {
  const QuizBuilderResult({
    required this.title,
    required this.questions,
  });

  final String title;
  final List<EditableQuizQuestion> questions;
}
