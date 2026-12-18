import 'package:equatable/equatable.dart';
import 'attendance_session.dart';
import 'user_profile.dart';

class AttendanceRecord extends Equatable {
  const AttendanceRecord({
    required this.recordId,
    required this.sessionId,
    required this.classId,
    required this.studentId,
    required this.studentName,
    required this.studentEmail,
    required this.mode,
    required this.status,
    required this.distanceMeters,
    required this.allowedRadiusMeters,
    required this.recordedAt,
    this.submittedAnswers,
    this.quizScore,
    this.totalQuestions,
  });

  final String recordId;
  final String sessionId;
  final String classId;
  final String studentId;
  final String studentName;
  final String studentEmail;
  final AttendanceMode mode;
  final String status;
  final double distanceMeters;
  final double allowedRadiusMeters;
  final DateTime recordedAt;
  final List<int>? submittedAnswers;
  final int? quizScore;
  final int? totalQuestions;

  factory AttendanceRecord.fromMap(Map<String, dynamic> map, {String? id}) {
    final rawAnswers = map['submittedAnswers'] as List<dynamic>?;
    return AttendanceRecord(
      recordId: map['recordId'] as String? ?? id ?? '',
      sessionId: map['sessionId'] as String? ?? '',
      classId: map['classId'] as String? ?? '',
      studentId: map['studentId'] as String? ?? '',
      studentName: map['studentName'] as String? ?? 'Student',
      studentEmail: map['studentEmail'] as String? ?? '',
      mode: AttendanceMode.fromValue(map['mode'] as String?),
      status: map['status'] as String? ?? 'present',
      distanceMeters: (map['distanceMeters'] as num?)?.toDouble() ?? 0.0,
      allowedRadiusMeters:
          (map['allowedRadiusMeters'] as num?)?.toDouble() ?? 25.0,
      recordedAt: parseFirestoreDateTime(map['recordedAt']),
      submittedAnswers: rawAnswers?.map((e) => (e as num).toInt()).toList(),
      quizScore: (map['quizScore'] as num?)?.toInt(),
      totalQuestions: (map['totalQuestions'] as num?)?.toInt(),
    );
  }

  @override
  List<Object?> get props => [
        recordId,
        sessionId,
        classId,
        studentId,
        studentName,
        studentEmail,
        mode,
        status,
        distanceMeters,
        allowedRadiusMeters,
        recordedAt,
        submittedAnswers,
        quizScore,
        totalQuestions,
      ];
}
