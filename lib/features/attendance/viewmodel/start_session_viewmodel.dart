import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/services/location_service.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/attendance_session.dart';
import '../../../data/models/quiz_models.dart';
import '../../../data/repositories/session_repository.dart';

class StartSessionState extends Equatable {
  const StartSessionState({
    this.mode = AttendanceMode.locationPunchIn,
    this.allowedRadiusMeters = AppConstants.defaultAllowedRadiusMeters,
    this.teacherLocation,
    this.isFetchingLocation = false,
    this.isSubmitting = false,
    this.quizTitle = '',
    this.quizQuestions = const [],
    this.createdSession,
    this.failure,
  });

  final AttendanceMode mode;
  final double allowedRadiusMeters;
  final DeviceLocation? teacherLocation;
  final bool isFetchingLocation;
  final bool isSubmitting;
  final String quizTitle;
  final List<EditableQuizQuestion> quizQuestions;
  final AttendanceSession? createdSession;
  final AppFailure? failure;

  bool get hasValidQuiz =>
      quizTitle.trim().length >= 2 &&
      quizTitle.trim().length <= 150 &&
      quizQuestions.length == AppConstants.requiredQuizQuestions &&
      quizQuestions.every((q) => q.isValid);

  bool get canStartSession {
    if (isSubmitting || isFetchingLocation || teacherLocation == null) {
      return false;
    }
    if (AppValidators.validateRadius(allowedRadiusMeters) != null) {
      return false;
    }
    if (mode == AttendanceMode.locationQuiz && !hasValidQuiz) {
      return false;
    }
    return true;
  }

  StartSessionState copyWith({
    AttendanceMode? mode,
    double? allowedRadiusMeters,
    DeviceLocation? teacherLocation,
    bool? isFetchingLocation,
    bool? isSubmitting,
    String? quizTitle,
    List<EditableQuizQuestion>? quizQuestions,
    AttendanceSession? createdSession,
    bool clearCreatedSession = false,
    AppFailure? failure,
    bool clearFailure = false,
  }) {
    return StartSessionState(
      mode: mode ?? this.mode,
      allowedRadiusMeters: allowedRadiusMeters ?? this.allowedRadiusMeters,
      teacherLocation: teacherLocation ?? this.teacherLocation,
      isFetchingLocation: isFetchingLocation ?? this.isFetchingLocation,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      quizTitle: quizTitle ?? this.quizTitle,
      quizQuestions: quizQuestions ?? this.quizQuestions,
      createdSession: clearCreatedSession
          ? null
          : (createdSession ?? this.createdSession),
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [
        mode,
        allowedRadiusMeters,
        teacherLocation,
        isFetchingLocation,
        isSubmitting,
        quizTitle,
        quizQuestions,
        createdSession,
        failure,
      ];
}

class StartSessionViewModel extends StateNotifier<StartSessionState> {
  StartSessionViewModel({
    required SessionRepository sessionRepository,
    required LocationService locationService,
  })  : _sessionRepository = sessionRepository,
        _locationService = locationService,
        super(const StartSessionState());

  final SessionRepository _sessionRepository;
  final LocationService _locationService;

  void setMode(AttendanceMode mode) {
    state = state.copyWith(mode: mode, clearFailure: true);
  }

  void setAllowedRadius(double radiusMeters) {
    state = state.copyWith(
      allowedRadiusMeters: radiusMeters,
      clearFailure: true,
    );
  }

  void setApprovedQuiz({
    required String title,
    required List<EditableQuizQuestion> questions,
  }) {
    state = state.copyWith(
      quizTitle: title.trim(),
      quizQuestions: List.unmodifiable(questions),
      clearFailure: true,
    );
  }

  Future<void> captureTeacherLocation() async {
    state = state.copyWith(isFetchingLocation: true, clearFailure: true);
    try {
      final location = await _locationService.getCurrentLocation();
      if (!mounted) return;
      if (location.isMocked) {
        state = state.copyWith(
          isFetchingLocation: false,
          failure: const AppFailure(
            code: 'mock-location-detected',
            message:
                'Mock or simulated location detected. Disable mock location providers before starting a session.',
          ),
        );
        return;
      }
      state = state.copyWith(
        isFetchingLocation: false,
        teacherLocation: location,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isFetchingLocation: false,
        failure: AppFailure.fromObject(e),
      );
    }
  }

  Future<AttendanceSession?> startSession({required String classId}) async {
    final radiusError = AppValidators.validateRadius(state.allowedRadiusMeters);
    if (radiusError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-radius', message: radiusError),
      );
      return null;
    }

    if (state.teacherLocation == null) {
      state = state.copyWith(
        failure: const AppFailure(
          code: 'missing-location',
          message: 'Capture your classroom GPS coordinates before starting.',
        ),
      );
      return null;
    }

    if (state.mode == AttendanceMode.locationQuiz && !state.hasValidQuiz) {
      state = state.copyWith(
        failure: const AppFailure(
          code: 'invalid-quiz',
          message:
              'Configure and save exactly 5 valid multiple-choice questions before starting a quiz session.',
        ),
      );
      return null;
    }

    state = state.copyWith(
      isSubmitting: true,
      clearFailure: true,
      clearCreatedSession: true,
    );

    try {
      final session = await _sessionRepository.createAttendanceSession(
        classId: classId,
        mode: state.mode,
        teacherLatitude: state.teacherLocation!.latitude,
        teacherLongitude: state.teacherLocation!.longitude,
        allowedRadiusMeters: state.allowedRadiusMeters,
        quizTitle:
            state.mode == AttendanceMode.locationQuiz ? state.quizTitle : null,
        quizQuestions: state.mode == AttendanceMode.locationQuiz
            ? state.quizQuestions
            : null,
      );

      if (!mounted) return session;
      state = state.copyWith(
        isSubmitting: false,
        createdSession: session,
      );
      return session;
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

final startSessionViewModelProvider = StateNotifierProvider.autoDispose<
    StartSessionViewModel, StartSessionState>(
  (ref) => StartSessionViewModel(
    sessionRepository: ref.watch(sessionRepositoryProvider),
    locationService: ref.watch(locationServiceProvider),
  ),
);
