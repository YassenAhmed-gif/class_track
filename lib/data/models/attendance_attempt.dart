import 'package:equatable/equatable.dart';
import 'attendance_session.dart';
import 'user_profile.dart';

class AttendanceAttempt extends Equatable {
  const AttendanceAttempt({
    required this.attemptId,
    required this.sessionId,
    required this.classId,
    required this.studentId,
    required this.studentName,
    required this.mode,
    required this.reasonCode,
    required this.message,
    required this.attemptedAt,
    this.distanceMeters,
    this.isMocked = false,
  });

  final String attemptId;
  final String sessionId;
  final String classId;
  final String studentId;
  final String studentName;
  final AttendanceMode mode;
  final String reasonCode;
  final String message;
  final DateTime attemptedAt;
  final double? distanceMeters;
  final bool isMocked;

  factory AttendanceAttempt.fromMap(Map<String, dynamic> map, {String? id}) {
    return AttendanceAttempt(
      attemptId: map['attemptId'] as String? ?? id ?? '',
      sessionId: map['sessionId'] as String? ?? '',
      classId: map['classId'] as String? ?? '',
      studentId: map['studentId'] as String? ?? '',
      studentName: map['studentName'] as String? ?? 'Student',
      mode: AttendanceMode.fromValue(map['mode'] as String?),
      reasonCode: map['reasonCode'] as String? ?? 'REJECTED',
      message: map['message'] as String? ?? 'Attendance attempt rejected.',
      attemptedAt: parseFirestoreDateTime(map['attemptedAt']),
      distanceMeters: (map['distanceMeters'] as num?)?.toDouble(),
      isMocked: map['isMocked'] as bool? ?? false,
    );
  }

  @override
  List<Object?> get props => [
        attemptId,
        sessionId,
        classId,
        studentId,
        studentName,
        mode,
        reasonCode,
        message,
        attemptedAt,
        distanceMeters,
        isMocked,
      ];
}
