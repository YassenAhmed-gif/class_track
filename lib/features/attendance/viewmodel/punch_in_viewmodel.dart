import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/services/location_service.dart';
import '../../../core/utils/haversine.dart';
import '../../../data/models/attendance_decision.dart';
import '../../../data/models/attendance_record.dart';
import '../../../data/models/attendance_session.dart';
import '../../../data/repositories/attendance_repository.dart';
import '../../../data/repositories/session_repository.dart';

class PunchInState extends Equatable {
  const PunchInState({
    this.studentLocation,
    this.estimatedDistanceMeters,
    this.serverClockOffset = Duration.zero,
    this.isFetchingLocation = false,
    this.isSubmitting = false,
    this.isSessionExpiredLocally = false,
    this.decision,
    this.failure,
  });

  final DeviceLocation? studentLocation;
  final double? estimatedDistanceMeters;
  final Duration serverClockOffset;
  final bool isFetchingLocation;
  final bool isSubmitting;
  final bool isSessionExpiredLocally;
  final AttendanceDecision? decision;
  final AppFailure? failure;

  bool isEstimatedInsideRadius(double allowedRadiusMeters) {
    final dist = estimatedDistanceMeters;
    if (dist == null) return false;
    return HaversineCalculator.isWithinAllowedRadius(
      distanceMeters: dist,
      allowedRadiusMeters: allowedRadiusMeters,
    );
  }

  PunchInState copyWith({
    DeviceLocation? studentLocation,
    double? estimatedDistanceMeters,
    Duration? serverClockOffset,
    bool? isFetchingLocation,
    bool? isSubmitting,
    bool? isSessionExpiredLocally,
    AttendanceDecision? decision,
    bool clearDecision = false,
    AppFailure? failure,
    bool clearFailure = false,
  }) {
    return PunchInState(
      studentLocation: studentLocation ?? this.studentLocation,
      estimatedDistanceMeters:
          estimatedDistanceMeters ?? this.estimatedDistanceMeters,
      serverClockOffset: serverClockOffset ?? this.serverClockOffset,
      isFetchingLocation: isFetchingLocation ?? this.isFetchingLocation,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isSessionExpiredLocally:
          isSessionExpiredLocally ?? this.isSessionExpiredLocally,
      decision: clearDecision ? null : (decision ?? this.decision),
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [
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

class PunchInViewModel extends StateNotifier<PunchInState> {
  PunchInViewModel({
    required AttendanceRepository attendanceRepository,
    required SessionRepository sessionRepository,
    required LocationService locationService,
  })  : _attendanceRepository = attendanceRepository,
        _sessionRepository = sessionRepository,
        _locationService = locationService,
        super(const PunchInState());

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

  Future<void> refreshLocation(AttendanceSession session) async {
    state = state.copyWith(isFetchingLocation: true, clearFailure: true);
    try {
      final loc = await _locationService.getCurrentLocation();
      if (!mounted) return;
      // Informational display distance only; backend re-computes authoritatively.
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

  Future<AttendanceDecision?> submitPunchIn(AttendanceSession session) async {
    if (state.studentLocation == null) {
      await refreshLocation(session);
      if (!mounted || state.studentLocation == null) return null;
    }

    final loc = state.studentLocation!;
    state = state.copyWith(
      isSubmitting: true,
      clearFailure: true,
    );

    try {
      final decision = await _attendanceRepository.submitPunchIn(
        sessionId: session.sessionId,
        latitude: loc.latitude,
        longitude: loc.longitude,
        accuracyMeters: loc.accuracyMeters,
        isMocked: loc.isMocked,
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
      // Never report attendance success if backend call failed / offline.
      state = state.copyWith(
        isSubmitting: false,
        failure: AppFailure.fromObject(e),
      );
      return null;
    }
  }
}

final sessionDetailProvider =
    StreamProvider.family<AttendanceSession?, String>((ref, sessionId) {
  return ref.watch(sessionRepositoryProvider).watchSessionById(sessionId);
});

final studentSessionRecordProvider = StreamProvider.autoDispose
    .family<AttendanceRecord?, ({String sessionId, String studentId})>(
  (ref, args) {
    return ref.watch(attendanceRepositoryProvider).watchStudentSessionRecord(
          sessionId: args.sessionId,
          studentId: args.studentId,
        );
  },
);

final punchInViewModelProvider =
    StateNotifierProvider.autoDispose<PunchInViewModel, PunchInState>(
  (ref) => PunchInViewModel(
    attendanceRepository: ref.watch(attendanceRepositoryProvider),
    sessionRepository: ref.watch(sessionRepositoryProvider),
    locationService: ref.watch(locationServiceProvider),
  ),
);
