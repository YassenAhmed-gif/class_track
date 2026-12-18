import 'package:equatable/equatable.dart';
import 'user_profile.dart';

class EnrollmentModel extends Equatable {
  const EnrollmentModel({
    required this.enrollmentId,
    required this.classId,
    required this.studentId,
    required this.studentName,
    required this.studentEmail,
    required this.enrolledAt,
    required this.status,
  });

  final String enrollmentId;
  final String classId;
  final String studentId;
  final String studentName;
  final String studentEmail;
  final DateTime enrolledAt;
  final String status;

  bool get isActive => status == 'active';

  factory EnrollmentModel.fromMap(Map<String, dynamic> map, {String? id}) {
    return EnrollmentModel(
      enrollmentId: map['enrollmentId'] as String? ?? id ?? '',
      classId: map['classId'] as String? ?? '',
      studentId: map['studentId'] as String? ?? '',
      studentName: map['studentName'] as String? ?? 'Student',
      studentEmail: map['studentEmail'] as String? ?? '',
      enrolledAt: parseFirestoreDateTime(
        map['enrolledAt'] ?? map['enrolledAtMillis'],
      ),
      status: map['status'] as String? ?? 'active',
    );
  }

  @override
  List<Object?> get props => [
        enrollmentId,
        classId,
        studentId,
        studentName,
        studentEmail,
        enrolledAt,
        status,
      ];
}
