import 'dart:convert';
import 'package:class_track/core/exceptions/app_exception.dart';
import 'package:class_track/core/services/location_service.dart';
import 'package:class_track/data/datasources/firebase_ai_quiz_repository.dart';
import 'package:class_track/data/models/attendance_decision.dart';
import 'package:class_track/data/models/attendance_session.dart';
import 'package:class_track/data/models/enrollment_model.dart';
import 'package:class_track/data/models/quiz_models.dart';
import 'package:class_track/features/ai_quiz_generator/viewmodel/ai_quiz_viewmodel.dart';
import 'package:class_track/features/attendance/viewmodel/punch_in_viewmodel.dart';
import 'package:class_track/features/attendance/viewmodel/start_session_viewmodel.dart';
import 'package:class_track/features/quiz/viewmodel/quiz_builder_viewmodel.dart';
import 'package:class_track/features/quiz/viewmodel/student_quiz_viewmodel.dart';
import 'package:class_track/features/teacher_dashboard/viewmodel/teacher_dashboard_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import '../fakes/fake_repositories.dart';

List<EditableQuizQuestion> _sampleFiveQuestions() {
  return List.generate(
    5,
    (i) => EditableQuizQuestion(
      id: 'q${i + 1}',
      prompt: 'Question ${i + 1}: Select the correct CS concept.',
      options: const ['Option A', 'Option B', 'Option C', 'Option D'],
      correctOptionIndex: i % 4,
      explanation: 'Explanation ${i + 1}',
    ),
  );
}

void main() {
  group('Phase 3 & 4 – Session Lifecycle & Mode 1 Punch-In', () {
    late FakeSessionRepository sessionRepo;
    late FakeAttendanceRepository attendanceRepo;
    late FakeLocationService locationService;
    late DateTime fakeNow;

    setUp(() {
      fakeNow = DateTime(2026, 12, 18, 10, 0, 0);
      sessionRepo = FakeSessionRepository()..serverClock = () => fakeNow;
      attendanceRepo = FakeAttendanceRepository(sessionRepository: sessionRepo);
      locationService = FakeLocationService();
    });

    test('Unit #4: creates 120s session with exact expiry and rejects punch-in after expiration', () async {
      final startVm = StartSessionViewModel(
        sessionRepository: sessionRepo,
        locationService: locationService,
      );
      await startVm.captureTeacherLocation();
      final session = await startVm.startSession(classId: 'c1');

      expect(session, isNotNull);
      expect(
        session!.expiryTime.difference(session.startTime).inSeconds,
        equals(120),
      );

      // Advance server clock past 120s expiry
      fakeNow = fakeNow.add(const Duration(seconds: 121));

      final punchVm = PunchInViewModel(
        attendanceRepository: attendanceRepo,
        sessionRepository: sessionRepo,
        locationService: locationService,
      );
      await punchVm.refreshLocation(session);
      final decision = await punchVm.submitPunchIn(session);

      expect(decision?.accepted, isFalse);
      expect(decision?.code, AttendanceDecisionCode.sessionExpired);

      startVm.dispose();
      punchVm.dispose();
    });

    test('Unit #5: enforces one-record-per-student rule (duplicate attendance rejected)', () async {
      final session = await sessionRepo.createAttendanceSession(
        classId: 'c1',
        mode: AttendanceMode.locationPunchIn,
        teacherLatitude: 30.0444,
        teacherLongitude: 31.2357,
        allowedRadiusMeters: 25.0,
      );

      final punchVm = PunchInViewModel(
        attendanceRepository: attendanceRepo,
        sessionRepository: sessionRepo,
        locationService: locationService,
      );

      final first = await punchVm.submitPunchIn(session);
      expect(first?.accepted, isTrue);
      expect(first?.code, AttendanceDecisionCode.accepted);

      final second = await punchVm.submitPunchIn(session);
      expect(second?.accepted, isFalse);
      expect(second?.code, AttendanceDecisionCode.alreadyRecorded);

      punchVm.dispose();
    });

    test('Unit #8: ViewModel with Fake Repository rejects outside-radius, mock GPS, and permission errors', () async {
      final session = await sessionRepo.createAttendanceSession(
        classId: 'c1',
        mode: AttendanceMode.locationPunchIn,
        teacherLatitude: 30.0444,
        teacherLongitude: 31.2357,
        allowedRadiusMeters: 25.0,
      );

      // ~111m away -> outside 25m radius
      locationService.nextLocation = DeviceLocation(
        latitude: 30.0454,
        longitude: 31.2357,
        accuracyMeters: 5.0,
        isMocked: false,
        capturedAt: fakeNow,
      );

      final punchVm = PunchInViewModel(
        attendanceRepository: attendanceRepo,
        sessionRepository: sessionRepo,
        locationService: locationService,
      );
      await punchVm.refreshLocation(session);
      final outsideDecision = await punchVm.submitPunchIn(session);
      expect(outsideDecision?.accepted, isFalse);
      expect(outsideDecision?.code, AttendanceDecisionCode.outsideRadius);

      // Mocked location inside radius -> rejected
      locationService.nextLocation = DeviceLocation(
        latitude: 30.0444,
        longitude: 31.2357,
        accuracyMeters: 5.0,
        isMocked: true,
        capturedAt: fakeNow,
      );
      await punchVm.refreshLocation(session);
      final mockDecision = await punchVm.submitPunchIn(session);
      expect(mockDecision?.accepted, isFalse);
      expect(mockDecision?.code, AttendanceDecisionCode.mockLocationDetected);

      // Permission denied -> error state without acceptance
      locationService.exceptionToThrow = const LocationException(
        code: 'location-permission-denied',
        message: 'Location permission is required.',
      );
      await punchVm.refreshLocation(session);
      expect(punchVm.state.failure?.code, 'location-permission-denied');

      punchVm.dispose();
    });
  });

  group('Phase 5 – Mode 2 Quiz Scoring & Required Answers', () {
    late FakeSessionRepository sessionRepo;
    late FakeAttendanceRepository attendanceRepo;
    late FakeLocationService locationService;

    setUp(() {
      sessionRepo = FakeSessionRepository();
      attendanceRepo = FakeAttendanceRepository(sessionRepository: sessionRepo);
      locationService = FakeLocationService();
    });

    test('Unit #6 & #7: requires all 5 answers and computes accurate server-side quiz score (5/5 and 2/5)', () async {
      final session = await sessionRepo.createAttendanceSession(
        classId: 'c1',
        mode: AttendanceMode.locationQuiz,
        teacherLatitude: 30.0444,
        teacherLongitude: 31.2357,
        allowedRadiusMeters: 25.0,
        quizTitle: 'Lecture 1 Quiz',
        quizQuestions: _sampleFiveQuestions(),
      );

      final quizVm = StudentQuizViewModel(
        attendanceRepository: attendanceRepo,
        sessionRepository: sessionRepo,
        locationService: locationService,
      );

      // Answer only 4 questions -> submission must be rejected locally
      for (var i = 0; i < 4; i++) {
        quizVm.selectAnswer(questionIndex: i, optionIndex: i % 4);
      }
      expect(quizVm.state.allFiveAnswered, isFalse);
      final incomplete = await quizVm.submitQuiz(session);
      expect(incomplete, isNull);
      expect(quizVm.state.failure?.code, 'incomplete-quiz');

      // Answer 5th question correctly -> perfect 5/5 score
      quizVm.selectAnswer(questionIndex: 4, optionIndex: 0);
      expect(quizVm.state.allFiveAnswered, isTrue);
      final perfect = await quizVm.submitQuiz(session);
      expect(perfect?.accepted, isTrue);
      expect(perfect?.quizScore, equals(5));

      // Second student submits only 2 correct answers -> score 2/5
      attendanceRepo.studentId = 'student_2';
      final quizVm2 = StudentQuizViewModel(
        attendanceRepository: attendanceRepo,
        sessionRepository: sessionRepo,
        locationService: locationService,
      );
      final partialAnswers = [0, 1, 0, 0, 1]; // matches q1(0) & q2(1) -> 2/5
      for (var i = 0; i < 5; i++) {
        quizVm2.selectAnswer(questionIndex: i, optionIndex: partialAnswers[i]);
      }
      final partial = await quizVm2.submitQuiz(session);
      expect(partial?.accepted, isTrue);
      expect(partial?.quizScore, equals(2));

      quizVm.dispose();
      quizVm2.dispose();
    });
  });

  group('Phase 7 & 8 – Teacher Dashboard Summary & AI Quiz Generator', () {
    test('computes enrolled, present, absent, percentage, and average quiz score accurately', () async {
      final sessionRepo = FakeSessionRepository();
      final attendanceRepo = FakeAttendanceRepository(sessionRepository: sessionRepo);
      final session = await sessionRepo.createAttendanceSession(
        classId: 'c1',
        mode: AttendanceMode.locationQuiz,
        teacherLatitude: 30.0444,
        teacherLongitude: 31.2357,
        allowedRadiusMeters: 25.0,
        quizTitle: 'AI Quiz',
        quizQuestions: _sampleFiveQuestions(),
      );

      await attendanceRepo.submitQuizAttendance(
        sessionId: session.sessionId,
        latitude: 30.0444,
        longitude: 31.2357,
        accuracyMeters: 5,
        isMocked: false,
        answers: const [0, 1, 2, 3, 0],
      );

      final enrollments = [
        EnrollmentModel(
          enrollmentId: 'c1_student_1',
          classId: 'c1',
          studentId: 'student_1',
          studentName: 'Alan',
          studentEmail: 'alan@uni.edu',
          enrolledAt: DateTime(2026),
          status: 'active',
        ),
        EnrollmentModel(
          enrollmentId: 'c1_student_2',
          classId: 'c1',
          studentId: 'student_2',
          studentName: 'Grace',
          studentEmail: 'grace@uni.edu',
          enrolledAt: DateTime(2026),
          status: 'active',
        ),
      ];

      final summary = TeacherDashboardSummary.compute(
        enrollments: enrollments,
        records: attendanceRepo.records.values.toList(),
        attempts: attendanceRepo.attempts,
      );

      expect(summary.totalEnrolled, 2);
      expect(summary.presentCount, 1);
      expect(summary.absentCount, 1);
      expect(summary.attendancePercentage, 50.0);
      expect(summary.averageQuizScore, 5.0);
    });

    test('AI Quiz ViewModel handles empty title, success, timeout, and teacher editing', () async {
      final aiRepo = FakeAiQuizRepository();
      final aiVm = AiQuizViewModel(aiQuizRepository: aiRepo);

      // Empty title rejected
      final emptyRes = await aiVm.generateQuestions('   ');
      expect(emptyRes, isNull);
      expect(aiVm.state.failure?.code, 'invalid-lecture-title');

      // Successful generation returns 5 editable questions
      final generated = await aiVm.generateQuestions(
        'Introduction to Artificial Intelligence',
      );
      expect(generated, isNotNull);
      expect(generated!.length, 5);

      // Teacher edits generated draft in QuizBuilderViewModel before saving
      final builderVm = QuizBuilderViewModel();
      builderVm.applyAiDraft(
        lectureTitle: 'Introduction to Artificial Intelligence',
        draftQuestions: generated,
      );
      builderVm.updateQuestionPrompt(0, 'Edited Question 1: What is an AI agent?');
      builderVm.setCorrectOption(0, 2);
      expect(builderVm.validateForSave(), isTrue);
      expect(builderVm.state.questions[0].correctOptionIndex, 2);

      // Timeout / offline failure handled gracefully
      aiRepo.exceptionToThrow = const NetworkException(
        code: 'deadline-exceeded',
        message: 'AI quiz generation timed out.',
      );
      final timedOut = await aiVm.generateQuestions('Machine Learning');
      expect(timedOut, isNull);
      expect(aiVm.state.failure?.code, 'deadline-exceeded');

      aiVm.dispose();
      builderVm.dispose();
    });

    test('local AI draft fallback produces 5 valid editable questions', () {
      final draft = FirebaseAiQuizRepository.buildLocalDraftQuiz(
        'Neural Networks',
      );
      expect(draft.model, FirebaseAiQuizRepository.localFallbackModel);
      expect(draft.lectureTitle, 'Neural Networks');
      expect(draft.questions.length, 5);
      expect(draft.questions.every((q) => q.isValid), isTrue);

      final builderVm = QuizBuilderViewModel();
      builderVm.applyAiDraft(
        lectureTitle: draft.lectureTitle,
        draftQuestions: draft.questions,
      );
      expect(builderVm.validateForSave(), isTrue);
      builderVm.dispose();
    });

    test('parses valid Gemini generateContent JSON response into 5 questions', () {
      final rawQuestions = List.generate(
        5,
        (i) => {
          'prompt': 'Which property describes gradient descent step ${i + 1}?',
          'options': [
            'Option A${i + 1}',
            'Option B${i + 1}',
            'Option C${i + 1}',
            'Option D${i + 1}',
          ],
          'correctOptionIndex': i % 4,
          'explanation': 'Concise explanation ${i + 1}.',
        },
      );
      final body = jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': jsonEncode(rawQuestions)},
              ],
            },
          },
        ],
      });

      final parsed = FirebaseAiQuizRepository.parseGeminiResponseBody(body);
      expect(parsed.length, 5);
      expect(parsed.every((q) => q.isValid), isTrue);
      expect(parsed[2].correctOptionIndex, 2);

      // Also strips markdown code fences if returned by the model.
      final fencedBody = jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': '```json\n${jsonEncode(rawQuestions)}\n```'},
              ],
            },
          },
        ],
      });
      final parsedFenced =
          FirebaseAiQuizRepository.parseGeminiResponseBody(fencedBody);
      expect(parsedFenced.length, 5);
    });

    test('rejects Gemini response with wrong question count', () {
      final body = jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode([
                    {
                      'prompt': 'Only one question here?',
                      'options': ['A', 'B', 'C', 'D'],
                      'correctOptionIndex': 0,
                      'explanation': 'Too few.',
                    },
                  ]),
                },
              ],
            },
          },
        ],
      });

      expect(
        () => FirebaseAiQuizRepository.parseGeminiResponseBody(body),
        throwsA(isA<AppException>()),
      );
    });

    test('maps Firebase AI not-enabled errors to actionable guidance', () {
      final mapped = FirebaseAiQuizRepository.mapFirebaseAiError(
        Exception('API has not been used in project classtrack-2962a (403)'),
      );
      expect(mapped.code, 'firebase-ai-not-enabled');
      expect(mapped.message, contains('AI Logic'));
      expect(mapped.message, contains('Gemini Developer API'));
    });
  });
}
