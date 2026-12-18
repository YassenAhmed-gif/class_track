import 'package:equatable/equatable.dart';
import '../../core/constants/app_constants.dart';
import 'user_profile.dart';

enum AttendanceMode {
  locationPunchIn('location_punch_in', 'Location Punch-In'),
  locationQuiz('location_quiz', 'Location-Restricted Quiz');

  const AttendanceMode(this.value, this.label);
  final String value;
  final String label;

  static AttendanceMode fromValue(String? raw) {
    return raw == 'location_quiz'
        ? AttendanceMode.locationQuiz
        : AttendanceMode.locationPunchIn;
  }
}

enum SessionStatus {
  active('active'),
  expired('expired'),
  closed('closed');

  const SessionStatus(this.value);
  final String value;

  static SessionStatus fromValue(String? raw) {
    switch (raw) {
      case 'active':
        return SessionStatus.active;
      case 'closed':
        return SessionStatus.closed;
      default:
        return SessionStatus.expired;
    }
  }
}

class AttendanceSession extends Equatable {
  const AttendanceSession({
    required this.sessionId,
    required this.classId,
    required this.teacherId,
    required this.mode,
    required this.teacherLatitude,
    required this.teacherLongitude,
    required this.allowedRadius,
    required this.durationSeconds,
    required this.startTime,
    required this.expiryTime,
    required this.status,
    required this.createdAt,
  });

  final String sessionId;
  final String classId;
  final String teacherId;
  final AttendanceMode mode;
  final double teacherLatitude;
  final double teacherLongitude;
  final double allowedRadius;
  final int durationSeconds;
  final DateTime startTime;
  final DateTime expiryTime;
  final SessionStatus status;
  final DateTime createdAt;

  /// Evaluates whether the session is currently active relative to [referenceNow].
  bool isEffectivelyActive(DateTime referenceNow) {
    return status == SessionStatus.active && referenceNow.isBefore(expiryTime);
  }

  factory AttendanceSession.fromMap(Map<String, dynamic> map, {String? id}) {
    return AttendanceSession(
      sessionId: map['sessionId'] as String? ?? id ?? '',
      classId: map['classId'] as String? ?? '',
      teacherId: map['teacherId'] as String? ?? '',
      mode: AttendanceMode.fromValue(map['mode'] as String?),
      teacherLatitude: (map['teacherLatitude'] as num?)?.toDouble() ?? 0.0,
      teacherLongitude: (map['teacherLongitude'] as num?)?.toDouble() ?? 0.0,
      allowedRadius: (map['allowedRadius'] as num?)?.toDouble() ??
          AppConstants.defaultAllowedRadiusMeters,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ??
          AppConstants.sessionDurationSeconds,
      startTime: parseFirestoreDateTime(
        map['startTime'] ?? map['startTimeMillis'],
      ),
      expiryTime: parseFirestoreDateTime(
        map['expiryTime'] ?? map['expiryTimeMillis'],
      ),
      status: SessionStatus.fromValue(map['status'] as String?),
      createdAt: parseFirestoreDateTime(
        map['createdAt'] ?? map['startTimeMillis'],
      ),
    );
  }

  @override
  List<Object?> get props => [
        sessionId,
        classId,
        teacherId,
        mode,
        teacherLatitude,
        teacherLongitude,
        allowedRadius,
        durationSeconds,
        startTime,
        expiryTime,
        status,
        createdAt,
      ];
}
