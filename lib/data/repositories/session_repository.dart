import '../models/attendance_session.dart';
import '../models/quiz_models.dart';

abstract class SessionRepository {
  Stream<List<AttendanceSession>> watchClassSessions(String classId);

  Stream<AttendanceSession?> watchSessionById(String sessionId);

  Stream<PublicQuiz?> watchPublicQuiz(String sessionId);

  Future<AttendanceSession> createAttendanceSession({
    required String classId,
    required AttendanceMode mode,
    required double teacherLatitude,
    required double teacherLongitude,
    required double allowedRadiusMeters,
    String? quizTitle,
    List<EditableQuizQuestion>? quizQuestions,
  });

  Future<void> closeAttendanceSession(String sessionId);

  /// Fetches server clock offset (`serverNow - deviceNow`) so countdown UI
  /// stays aligned with the backend clock.
  Future<Duration> fetchServerClockOffset();
}
