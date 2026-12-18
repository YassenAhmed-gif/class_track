import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../data/models/attendance_attempt.dart';
import '../../../data/models/attendance_record.dart';
import '../../../data/models/attendance_session.dart';
import '../../../data/models/enrollment_model.dart';

class TeacherDashboardSummary extends Equatable {
  const TeacherDashboardSummary({
    required this.enrolledStudents,
    required this.presentRecords,
    required this.absentStudents,
    required this.rejectedAttempts,
    required this.attendancePercentage,
    this.averageQuizScore,
  });

  final List<EnrollmentModel> enrolledStudents;
  final List<AttendanceRecord> presentRecords;
  final List<EnrollmentModel> absentStudents;
  final List<AttendanceAttempt> rejectedAttempts;
  final double attendancePercentage;
  final double? averageQuizScore;

  int get totalEnrolled => enrolledStudents.length;
  int get presentCount => presentRecords.length;
  int get absentCount => absentStudents.length;
  int get rejectedCount => rejectedAttempts.length;

  factory TeacherDashboardSummary.compute({
    required List<EnrollmentModel> enrollments,
    required List<AttendanceRecord> records,
    required List<AttendanceAttempt> attempts,
  }) {
    final presentIds = records.map((r) => r.studentId).toSet();
    final absent = enrollments
        .where((e) => !presentIds.contains(e.studentId))
        .toList();

    final pct = enrollments.isEmpty
        ? 0.0
        : (records.length / enrollments.length) * 100.0;

    final scored = records.where((r) => r.quizScore != null).toList();
    final avgScore = scored.isEmpty
        ? null
        : scored.map((r) => r.quizScore!).reduce((a, b) => a + b) /
            scored.length;

    return TeacherDashboardSummary(
      enrolledStudents: enrollments,
      presentRecords: records,
      absentStudents: absent,
      rejectedAttempts: attempts,
      attendancePercentage: pct.clamp(0.0, 100.0),
      averageQuizScore: avgScore,
    );
  }

  @override
  List<Object?> get props => [
        enrolledStudents,
        presentRecords,
        absentStudents,
        rejectedAttempts,
        attendancePercentage,
        averageQuizScore,
      ];
}

// Auto-disposed stream providers prevent memory leaks when navigating away.
final sessionRecordsStreamProvider =
    StreamProvider.autoDispose.family<List<AttendanceRecord>, String>(
  (ref, sessionId) =>
      ref.watch(attendanceRepositoryProvider).watchSessionRecords(sessionId),
);

final sessionAttemptsStreamProvider =
    StreamProvider.autoDispose.family<List<AttendanceAttempt>, String>(
  (ref, sessionId) =>
      ref.watch(attendanceRepositoryProvider).watchSessionAttempts(sessionId),
);

final liveSessionStreamProvider =
    StreamProvider.autoDispose.family<AttendanceSession?, String>(
  (ref, sessionId) =>
      ref.watch(sessionRepositoryProvider).watchSessionById(sessionId),
);

final liveClassEnrollmentsProvider =
    StreamProvider.autoDispose.family<List<EnrollmentModel>, String>(
  (ref, classId) =>
      ref.watch(classRepositoryProvider).watchClassEnrollments(classId),
);
