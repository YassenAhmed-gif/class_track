import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/constants/app_constants.dart';
import '../../core/exceptions/app_exception.dart';
import '../../core/utils/haversine.dart';
import '../models/attendance_session.dart';
import '../models/quiz_models.dart';
import '../repositories/session_repository.dart';
import 'firebase_error_mapper.dart';

class FirebaseSessionRepository implements SessionRepository {
  FirebaseSessionRepository({
    required FirebaseFirestore firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  @override
  Stream<List<AttendanceSession>> watchClassSessions(String classId) {
    return _firestore
        .collection(AppConstants.attendanceSessionsCollection)
        .where('classId', isEqualTo: classId)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((doc) => AttendanceSession.fromMap(doc.data(), id: doc.id))
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  @override
  Stream<AttendanceSession?> watchSessionById(String sessionId) {
    return _firestore
        .collection(AppConstants.attendanceSessionsCollection)
        .doc(sessionId)
        .snapshots()
        .map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return AttendanceSession.fromMap(snap.data()!, id: snap.id);
    });
  }

  @override
  Stream<PublicQuiz?> watchPublicQuiz(String sessionId) {
    return _firestore
        .collection(AppConstants.quizzesCollection)
        .doc(sessionId)
        .snapshots()
        .map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return PublicQuiz.fromMap(snap.data()!, id: snap.id);
    });
  }

  @override
  Future<AttendanceSession> createAttendanceSession({
    required String classId,
    required AttendanceMode mode,
    required double teacherLatitude,
    required double teacherLongitude,
    required double allowedRadiusMeters,
    String? quizTitle,
    List<EditableQuizQuestion>? quizQuestions,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException(
        code: 'unauthenticated',
        message: 'You must be signed in to start an attendance session.',
      );
    }

    if (!HaversineCalculator.areValidCoordinates(
      latitude: teacherLatitude,
      longitude: teacherLongitude,
    )) {
      throw const ValidationException(
        code: 'invalid-coordinates',
        message: 'Valid GPS coordinates are required to start a session.',
      );
    }

    if (allowedRadiusMeters < AppConstants.minAllowedRadiusMeters ||
        allowedRadiusMeters > AppConstants.maxAllowedRadiusMeters) {
      throw const ValidationException(
        code: 'invalid-radius',
        message:
            'Allowed radius must be between ${AppConstants.minAllowedRadiusMeters}m '
            'and ${AppConstants.maxAllowedRadiusMeters}m.',
      );
    }

    if (mode == AttendanceMode.locationQuiz) {
      final questions = quizQuestions ?? const [];
      if (questions.length != AppConstants.requiredQuizQuestions ||
          questions.any((q) => !q.isValid)) {
        throw const ValidationException(
          code: 'invalid-quiz',
          message:
              'Please provide ${AppConstants.requiredQuizQuestions} valid quiz questions.',
        );
      }
    }

    try {
      final sessionRef = _firestore
          .collection(AppConstants.attendanceSessionsCollection)
          .doc();
      final sessionId = sessionRef.id;
      final now = DateTime.now();
      final durationSeconds = AppConstants.sessionDurationSeconds;
      final expiryTime = now.add(Duration(seconds: durationSeconds));

      final batch = _firestore.batch();
      batch.set(sessionRef, {
        'sessionId': sessionId,
        'classId': classId,
        'teacherId': user.uid,
        'mode': mode.value,
        'teacherLatitude': teacherLatitude,
        'teacherLongitude': teacherLongitude,
        'allowedRadius': allowedRadiusMeters,
        'durationSeconds': durationSeconds,
        'startTime': Timestamp.fromDate(now),
        'startTimeMillis': now.millisecondsSinceEpoch,
        'expiryTime': Timestamp.fromDate(expiryTime),
        'expiryTimeMillis': expiryTime.millisecondsSinceEpoch,
        'status': SessionStatus.active.value,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mode == AttendanceMode.locationQuiz && quizQuestions != null) {
        final publicQuestions = quizQuestions
            .map(
              (q) => {
                'id': q.id,
                'prompt': q.prompt.trim(),
                'options': q.options.map((o) => o.trim()).toList(),
              },
            )
            .toList();

        final quizRef =
            _firestore.collection(AppConstants.quizzesCollection).doc(sessionId);
        batch.set(quizRef, {
          'quizId': sessionId,
          'sessionId': sessionId,
          'classId': classId,
          'teacherId': user.uid,
          'title': (quizTitle?.trim().isNotEmpty == true)
              ? quizTitle!.trim()
              : 'Attendance Quiz',
          'questions': publicQuestions,
          'createdAt': FieldValue.serverTimestamp(),
        });

        final answerKeyRef = _firestore
            .collection(AppConstants.quizAnswerKeysCollection)
            .doc(sessionId);
        batch.set(answerKeyRef, {
          'quizId': sessionId,
          'sessionId': sessionId,
          'classId': classId,
          'teacherId': user.uid,
          'correctOptionIndices':
              quizQuestions.map((q) => q.correctOptionIndex).toList(),
          'explanations':
              quizQuestions.map((q) => q.explanation.trim()).toList(),
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      await batch.commit();

      return AttendanceSession(
        sessionId: sessionId,
        classId: classId,
        teacherId: user.uid,
        mode: mode,
        teacherLatitude: teacherLatitude,
        teacherLongitude: teacherLongitude,
        allowedRadius: allowedRadiusMeters,
        durationSeconds: durationSeconds,
        startTime: now,
        expiryTime: expiryTime,
        status: SessionStatus.active,
        createdAt: now,
      );
    } on FirebaseException catch (e) {
      throw FirebaseErrorMapper.mapFirebaseException(e);
    }
  }

  @override
  Future<void> closeAttendanceSession(String sessionId) async {
    try {
      await _firestore
          .collection(AppConstants.attendanceSessionsCollection)
          .doc(sessionId)
          .update({
        'status': SessionStatus.closed.value,
      });
    } on FirebaseException catch (e) {
      throw FirebaseErrorMapper.mapFirebaseException(e);
    }
  }

  @override
  Future<Duration> fetchServerClockOffset() async {
    // Runs directly on Firestore without requiring the getServerTime Cloud Function.
    return Duration.zero;
  }
}
