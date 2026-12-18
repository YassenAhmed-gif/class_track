/// Central application constants for ClassTrack.
class AppConstants {
  AppConstants._();

  static const String appName = 'ClassTrack';
  static const String appSubtitle = 'Smart Mobile Attendance & Quiz System';

  // Attendance session rules
  static const int sessionDurationSeconds = 120;
  static const double defaultAllowedRadiusMeters = 25.0;
  static const double minAllowedRadiusMeters = 5.0;
  static const double maxAllowedRadiusMeters = 500.0;
  static const double maxAllowedAccuracyMeters = 100.0;

  // Quiz rules
  static const int requiredQuizQuestions = 5;
  static const int requiredOptionsPerQuestion = 4;

  // Firestore collection names
  static const String usersCollection = 'users';
  static const String classesCollection = 'classes';
  static const String enrollmentsCollection = 'enrollments';
  static const String attendanceSessionsCollection = 'attendance_sessions';
  static const String quizzesCollection = 'quizzes';
  static const String quizAnswerKeysCollection = 'quiz_answer_keys';
  static const String attendanceRecordsCollection = 'attendance_records';
  static const String attendanceAttemptsCollection = 'attendance_attempts';

  // Cloud Function names
  static const String fnCreateClass = 'createClass';
  static const String fnJoinClassByCode = 'joinClassByCode';
  static const String fnCreateAttendanceSession = 'createAttendanceSession';
  static const String fnCloseAttendanceSession = 'closeAttendanceSession';
  static const String fnSubmitPunchIn = 'submitPunchIn';
  static const String fnSubmitQuizAttendance = 'submitQuizAttendance';
  static const String fnGenerateAiQuiz = 'generateAiQuiz';
  static const String fnGetServerTime = 'getServerTime';
}
