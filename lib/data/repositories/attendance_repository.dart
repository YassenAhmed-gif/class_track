import '../models/attendance_attempt.dart';
import '../models/attendance_decision.dart';
import '../models/attendance_record.dart';

abstract class AttendanceRepository {
  Future<AttendanceDecision> submitPunchIn({
    required String sessionId,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required bool isMocked,
  });

  Future<AttendanceDecision> submitQuizAttendance({
    required String sessionId,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required bool isMocked,
    required List<int> answers,
  });

  Stream<List<AttendanceRecord>> watchSessionRecords(String sessionId);

  Stream<List<AttendanceAttempt>> watchSessionAttempts(String sessionId);

  Stream<AttendanceRecord?> watchStudentSessionRecord({
    required String sessionId,
    required String studentId,
  });
}
