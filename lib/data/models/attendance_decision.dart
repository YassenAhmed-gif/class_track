import 'package:equatable/equatable.dart';

enum AttendanceDecisionCode {
  accepted('ACCEPTED'),
  outsideRadius('OUTSIDE_RADIUS'),
  sessionExpired('SESSION_EXPIRED'),
  alreadyRecorded('ALREADY_RECORDED'),
  notEnrolled('NOT_ENROLLED'),
  invalidCoordinates('INVALID_COORDINATES'),
  mockLocationDetected('MOCK_LOCATION_DETECTED'),
  lowLocationAccuracy('LOW_LOCATION_ACCURACY'),
  wrongSessionMode('WRONG_SESSION_MODE'),
  unknown('UNKNOWN');

  const AttendanceDecisionCode(this.value);
  final String value;

  static AttendanceDecisionCode fromValue(String? raw) {
    for (final code in values) {
      if (code.value == raw) return code;
    }
    return AttendanceDecisionCode.unknown;
  }
}

class AttendanceDecision extends Equatable {
  const AttendanceDecision({
    required this.accepted,
    required this.code,
    required this.message,
    this.distanceMeters,
    this.allowedRadiusMeters,
    this.recordedAt,
    this.quizScore,
    this.totalQuestions,
  });

  final bool accepted;
  final AttendanceDecisionCode code;
  final String message;
  final double? distanceMeters;
  final double? allowedRadiusMeters;
  final DateTime? recordedAt;
  final int? quizScore;
  final int? totalQuestions;

  factory AttendanceDecision.fromMap(Map<String, dynamic> map) {
    final recordedMillis = (map['recordedAtMillis'] as num?)?.toInt();
    return AttendanceDecision(
      accepted: map['accepted'] as bool? ?? false,
      code: AttendanceDecisionCode.fromValue(map['code'] as String?),
      message: map['message'] as String? ?? '',
      distanceMeters: (map['distanceMeters'] as num?)?.toDouble(),
      allowedRadiusMeters: (map['allowedRadiusMeters'] as num?)?.toDouble(),
      recordedAt: recordedMillis != null
          ? DateTime.fromMillisecondsSinceEpoch(recordedMillis)
          : null,
      quizScore: (map['quizScore'] as num?)?.toInt(),
      totalQuestions: (map['totalQuestions'] as num?)?.toInt(),
    );
  }

  @override
  List<Object?> get props => [
        accepted,
        code,
        message,
        distanceMeters,
        allowedRadiusMeters,
        recordedAt,
        quizScore,
        totalQuestions,
      ];
}
