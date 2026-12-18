import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/services/location_service.dart';
import '../../../core/utils/haversine.dart';
import '../../../data/models/attendance_decision.dart';
import '../../../data/models/attendance_session.dart';
import '../../../data/models/quiz_models.dart';
import '../../../data/repositories/attendance_repository.dart';
import '../../../data/repositories/session_repository.dart';

class StudentQuizState extends Equatable {
  const StudentQuizState({
    this.selectedAnswers = const {},
    this.studentLocation,
    this.estimatedDistanceMeters,
    this.serverClockOffset = Duration.zero,
    this.isFetchingLocation = false,
    this.isSubmitting = false,
    this.isSessionExpiredLocally = false,
    this.decision,
    this.failure,
  });

  final Map<int, int> selectedAnswers;
  final DeviceLocation? studentLocation;
  final double? estimatedDistanceMeters;
  final Duration serverClockOffset;
  final bool isFetchingLocation;
  final bool isSubmitting;
  final bool isSessionExpiredLocally;
  final AttendanceDecision? decision;
  final AppFailure? failure;

  bool get allFiveAnswered {
    for (var i = 0; i < AppConstants.requiredQuizQuestions; i++) {
      final ans = selectedAnswers[i];
      if (ans == null || ans < 0 || ans >= AppConstants.requiredOptionsPerQuestion) {
        return false;
      }
    }
    return true;
  }

  int get answeredCount => selectedAnswers.length;

  List<int>? get orderedAnswers {
    if (!allFiveAnswered) return null;
    return List<int>.generate(
      AppConstants.requiredQuizQuestions,
      (i) => selectedAnswers[i]!,
    );
  }

  bool isEstimatedInsideRadius(double allowedRadiusMeters) {
    final dist = estimatedDistanceMeters;
    if (dist == null) return false;
    return HaversineCalculator.isWithinAllowedRadius(
      distanceMeters: dist,
      allowedRadiusMeters: allowedRadiusMeters,
    );
  }

  StudentQuizState copyWith({
    Map<int, int>? selectedAnswers,
    DeviceLocation? studentLocation,
    double? estimatedDistanceMeters,
    Duration? serverClockOffset,
    bool? isFetchingLocation,
    bool? isSubmitting,
    bool? isSessionExpiredLocally,
    AttendanceDecision? decision,
    AppFailure? failure,
    bool clearFailure = false,
  }) {
    return StudentQuizState(
      selectedAnswers: selectedAnswers ?? this.selectedAnswers,
      studentLocation: studentLocation ?? this.studentLocation,
      estimatedDistanceMeters:
          estimatedDistanceMeters ?? this.estimatedDistanceMeters,
      serverClockOffset: serverClockOffset ?? this.serverClockOffset,
      isFetchingLocation: isFetchingLocation ?? this.isFetchingLocation,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isSessionExpiredLocally:
          isSessionExpiredLocally ?? this.isSessionExpiredLocally,
      decision: decision ?? this.decision,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [
        selectedAnswers,
        studentLocation,
        estimatedDistanceMeters,
        serverClockOffset,
        isFetchingLocation,
        isSubmitting,
        isSessionExpiredLocally,
        decision,
        failure,
      ];
}

class StudentQuizViewModel extends StateNotifier<StudentQuizState> {
  StudentQuizViewModel({
    required AttendanceRepository attendanceRepository,
    required SessionRepository sessionRepository,
    required LocationService locationService,
  })  : _attendanceRepository = attendanceRepository,
        _sessionRepository = sessionRepository,
        _locationService = locationService,
        super(const StudentQuizState());

  final AttendanceRepository _attendanceRepository;
  final SessionRepository _sessionRepository;
  final LocationService _locationService;

  Future<void> syncServerClock() async {
    final offset = await _sessionRepository.fetchServerClockOffset();
    if (mounted) {
      state = state.copyWith(serverClockOffset: offset);
    }
  }

  void markExpiredLocally() {
    if (!state.isSessionExpiredLocally) {
      state = state.copyWith(isSessionExpiredLocally: true);
    }
  }

  void selectAnswer({required int questionIndex, required int optionIndex}) {
    if (questionIndex < 0 ||
        questionIndex >= AppConstants.requiredQuizQuestions ||
        optionIndex < 0 ||
        optionIndex >= AppConstants.requiredOptionsPerQuestion) {
      return;
    }
    final next = Map<int, int>.from(state.selectedAnswers);
    next[questionIndex] = optionIndex;
    state = state.copyWith(selectedAnswers: next, clearFailure: true);
  }

  Future<void> refreshLocation(AttendanceSession session) async {
    state = state.copyWith(isFetchingLocation: true, clearFailure: true);
    try {
      final loc = await _locationService.getCurrentLocation();
      if (!mounted) return;
      final distance = HaversineCalculator.distanceMeters(
        lat1: session.teacherLatitude,
        lon1: session.teacherLongitude,
        lat2: loc.latitude,
        lon2: loc.longitude,
      );
      state = state.copyWith(
        isFetchingLocation: false,
        studentLocation: loc,
        estimatedDistanceMeters: distance,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isFetchingLocation: false,
        failure: AppFailure.fromObject(e),
      );
    }
  }

  Future<AttendanceDecision?> submitQuiz(AttendanceSession session) async {
    final answers = state.orderedAnswers;
    if (answers == null) {
      state = state.copyWith(
        failure: const AppFailure(
          code: 'incomplete-quiz',
          message: 'Please answer all 5 questions before submitting.',
        ),
      );
      return null;
    }

    if (state.studentLocation == null) {
      await refreshLocation(session);
      if (!mounted || state.studentLocation == null) return null;
    }

    final loc = state.studentLocation!;
    state = state.copyWith(isSubmitting: true, clearFailure: true);

    try {
      final decision = await _attendanceRepository.submitQuizAttendance(
        sessionId: session.sessionId,
        latitude: loc.latitude,
        longitude: loc.longitude,
        accuracyMeters: loc.accuracyMeters,
        isMocked: loc.isMocked,
        answers: answers,
      );
      if (!mounted) return decision;
      state = state.copyWith(
        isSubmitting: false,
        decision: decision,
        isSessionExpiredLocally:
            state.isSessionExpiredLocally ||
            decision.code == AttendanceDecisionCode.sessionExpired,
        estimatedDistanceMeters:
            decision.distanceMeters ?? state.estimatedDistanceMeters,
      );
      return decision;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isSubmitting: false,
        failure: AppFailure.fromObject(e),
      );
      return null;
    }
  }
}

final publicQuizProvider =
    StreamProvider.family<PublicQuiz?, String>((ref, sessionId) {
  return ref.watch(sessionRepositoryProvider).watchPublicQuiz(sessionId);
});

final studentQuizViewModelProvider =
    StateNotifierProvider.autoDispose<StudentQuizViewModel, StudentQuizState>(
  (ref) => StudentQuizViewModel(
    attendanceRepository: ref.watch(attendanceRepositoryProvider),
    sessionRepository: ref.watch(sessionRepositoryProvider),
    locationService: ref.watch(locationServiceProvider),
  ),
);
